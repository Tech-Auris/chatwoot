# rubocop:disable Metrics/ClassLength
# Runs an execution's blocks until it must wait (reply, time, Secretária),
# pause between balloons, or finish. Called by Flows::RunJob with one input:
#   start                 — the execution was just created at the Início block;
#   resume                — a pause between balloons is over (`token` matches);
#   message               — the patient wrote (unread messages are pulled by id);
#   timeout               — the sweep found the wait or its reminder due;
#   secretary_transferred — the AI went off by someone else while the Secretária conducted;
#   subflow_done          — the flow called by "Executar fluxo" ended (`child_id`, `status`).
#
# The run claims the execution by moving it to `executing` under its row lock;
# every later state write is guarded on still being `executing`, so a listener
# ending the execution meanwhile (human replied, resolved…) wins and the run
# stops without sending anything else. A run that took over the conversation
# never sends a message with the AI on.
class Flows::Runner
  MAX_STEPS = 50
  VIRTUAL_SECRETARY_ID = '__secretary'.freeze
  VIRTUAL_TRANSFER_PREFIX = '__transfer:'.freeze

  HANDLERS = {
    'start' => 'Flows::Nodes::StartNode', 'message' => 'Flows::Nodes::MessageNode', 'question' => 'Flows::Nodes::QuestionNode',
    'menu' => 'Flows::Nodes::MenuNode', 'template' => 'Flows::Nodes::TemplateNode', 'condition' => 'Flows::Nodes::ConditionNode',
    'schedule' => 'Flows::Nodes::ScheduleNode', 'wait' => 'Flows::Nodes::WaitNode', 'crm_action' => 'Flows::Nodes::CrmActionNode',
    'webhook' => 'Flows::Nodes::WebhookNode', 'secretary' => 'Flows::Nodes::SecretaryNode', 'transfer' => 'Flows::Nodes::TransferNode',
    'subflow' => 'Flows::Nodes::SubflowNode', 'audience' => 'Flows::Nodes::AudienceNode', 'end' => 'Flows::Nodes::EndNode'
  }.freeze

  class Aborted < StandardError; end
  class AiTurnedOn < StandardError; end
  class Busy < StandardError; end

  attr_reader :execution

  delegate :conversation, :flow, to: :execution

  # Blocks that are not in the graph: the "Secretária Auris" and "Transferir" destinations
  # of the Configurações (no-reply fallback and stop words).
  def self.virtual_node(id)
    if id == VIRTUAL_SECRETARY_ID
      { 'id' => id, 'type' => 'secretary', 'data' => {} }
    elsif id.to_s.start_with?(VIRTUAL_TRANSFER_PREFIX)
      { 'id' => id, 'type' => 'transfer', 'data' => { 'team_id' => id.delete_prefix(VIRTUAL_TRANSFER_PREFIX).presence&.to_i } }
    end
  end

  def initialize(execution, input = {})
    @execution = execution
    @input = input.to_h.with_indifferent_access
    @steps = 0
  end

  def perform
    return unless claim

    I18n.with_locale(locale) { Flows::Actor.as(flow, depth: execution.chain_depth) { run } }
  rescue Aborted
    nil
  rescue AiTurnedOn
    finish(:ai_enabled_elsewhere)
  rescue Busy
    finish(:busy)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: execution.account).capture_exception
    fail_with_note(:error)
  end

  def version
    execution.flow_version
  end

  def settings
    @settings ||= Flow::DEFAULT_SETTINGS.deep_merge(version.settings || {})
  end

  # --- API for the block handlers ---------------------------------------------------------------

  # options: private, content_type, content_attributes, attachments, template_params.
  def send_message(node, content:, **options) # rubocop:disable Metrics/AbcSize
    raise Aborted unless still_ours?

    ensure_conversation!(node.dig('data', 'inbox_id'))
    raise AiTurnedOn if execution.takeover? && !options[:private] && conversation.reload.ai_status_enabled?

    attributes = { flow_execution_id: execution.id, flow_node_id: node['id'], flow_name: flow.name,
                   flow_node_name: node.dig('data', 'name').presence }.merge(options[:content_attributes] || {}).compact
    params = options.except(:content_attributes).merge(content: content, content_attributes: attributes).compact
    message = Messages::MessageBuilder.new(nil, conversation, params).perform
    execution.log!('message_sent', node: node, node_name: node.dig('data', 'name'), content: content.to_s.truncate(300)) unless options[:private]
    message
  end

  def turn_ai(enabled)
    conversation.reload.set_ai_status!(enabled)
  end

  # Holds the conversation (AI off) to talk to the patient and wait for the answer. Only one run
  # holds a conversation: when another one does, this run ends (Busy).
  def take_over!(node) # rubocop:disable Metrics/AbcSize
    ensure_conversation!(node.dig('data', 'inbox_id'))
    return if execution.takeover?

    holder = conversation.flow_executions.unfinished.where.not(id: execution.id).find_by(takeover: true)
    busy!(holder) if holder
    execution.assign_attributes(takeover: true, ai_enabled_before: conversation.reload.ai_status_enabled?)
    # A savepoint, so a run racing for the same conversation (unique index) doesn't abort an outer transaction.
    FlowExecution.transaction(requires_new: true) { save_state! }
    execution.log!('ai_disabled', node: node) if execution.ai_enabled_before?
    turn_ai(false)
  rescue ActiveRecord::RecordNotUnique
    execution.takeover = false
    busy!(conversation.flow_executions.unfinished.find_by(takeover: true))
  end

  def busy!(holder)
    holder&.log!('start_ignored', flow_name: flow.name, reason: 'busy')
    raise Busy
  end

  # "Executar fluxo": the called flow runs for the same contact and conversation; a conversation
  # this run holds goes to it (taken back if it does not start). It is only enqueued once this run
  # has parked on it (park), so it can never end before there is someone waiting for it.
  def start_subflow!(called)
    held = execution.takeover?
    if held
      execution.takeover = false
      save_state!
    end
    result = Flows::StartService.new(flow: called, conversation: conversation, contact: execution.contact,
                                     started_by: :subflow, parent: execution, held: held, enqueue: false).perform
    if result.started?
      execution.context['subflow_execution_id'] = result.execution.id
    elsif held
      execution.takeover = true
      save_state!
    end
    result
  end

  # The Secretária takes the conversation back (she turned the AI on): the run no longer holds it.
  def release_conversation!
    execution.takeover = false
    save_state!
  end

  # A block that sends through a chosen inbox moves the run to the contact's conversation there
  # (opened when there is none), so the next answers are awaited there too. A conversation the
  # run held on the way gets its AI back, as if the run had ended there.
  def use_inbox!(inbox_id) # rubocop:disable Metrics/AbcSize
    return if conversation&.inbox_id == inbox_id.to_i
    raise ArgumentError, 'flow run without contact' if execution.contact.nil?

    give_back_conversation! if execution.takeover?
    target = execution.contact.conversations.where(inbox_id: inbox_id).order(last_activity_at: :desc, id: :desc).first
    execution.conversation = target || Flows::ConversationOpener.new(execution.contact, inbox_id).perform
    save_state!
    execution.log!('inbox_switched', inbox_name: conversation.inbox.name)
  end

  # A run started for a contact (pipeline, scheduled, webhook) gets the contact's latest conversation,
  # or a new one in the given inbox (or the flow's default inbox), the first time it needs one.
  def ensure_conversation!(inbox_id = nil, open: true)
    return conversation if conversation
    raise ArgumentError, 'flow run without contact' if execution.contact.nil?

    found = execution.contact.conversations.order(last_activity_at: :desc, id: :desc).first
    found ||= Flows::ConversationOpener.new(execution.contact, inbox_id.presence || settings['default_inbox_id']).perform if open
    return if found.nil?

    execution.conversation = found
    save_state!
    found
  end

  def typing_on
    return if conversation.nil?

    channel = conversation.inbox.channel
    channel.toggle_typing_status(Events::Types::CONVERSATION_TYPING_ON, conversation: conversation) if channel.respond_to?(:toggle_typing_status)
  rescue StandardError
    nil
  end

  def wait_for_reply(node, own_minutes = nil)
    minutes = own_minutes || settings.dig('no_reply', 'timeout_minutes').to_i
    minutes = 30 unless minutes.positive?
    reminder = settings.dig('no_reply', 'reminder_minutes').to_i
    reminded = execution.context.dig('reminded', node['id']).present?
    @reminder_due_at = (Time.current + reminder.minutes if reminder.positive? && reminder < minutes && !reminded)
    Flows::Result.wait(:reply, due_at: Time.current + minutes.minutes)
  end

  # The Configurações destination for "sem resposta" and the stop words: end, Secretária or a team.
  def fallback_result(config, end_reason)
    config ||= {}
    case config['type']
    when 'secretary' then enter(self.class.virtual_node(VIRTUAL_SECRETARY_ID))
    when 'transfer' then enter(self.class.virtual_node("#{VIRTUAL_TRANSFER_PREFIX}#{config['team_id']}"))
    else Flows::Result.finish(end_reason)
    end
  end

  private

  def give_back_conversation!
    previous = conversation
    release_conversation!
    previous.reload.set_ai_status!(execution.ai_enabled_before)
    Flows::Broadcast.perform(previous)
  end

  def kind
    @input[:kind].to_s
  end

  def claim
    execution.with_lock do
      next false unless input_applies?

      execution.update!(status: :executing)
      true
    end
  end

  def input_applies? # rubocop:disable Metrics/CyclomaticComplexity
    case kind
    when 'start' then execution.running? && execution.current_node_id == 'start'
    when 'resume' then execution.running? && execution.context['resume_token'] == @input[:token]
    when 'message' then execution.waiting? && %w[reply time].include?(execution.waiting_for)
    when 'timeout' then execution.waiting? && due?
    when 'secretary_transferred' then execution.with_secretary?
    when 'subflow_done' then waiting_for_child?
    else false
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def waiting_for_child?
    execution.waiting? && execution.waiting_for == 'subflow' && execution.context['subflow_execution_id'].to_i == @input[:child_id].to_i
  end

  def due?
    now = Time.current
    (execution.due_at.present? && execution.due_at <= now) || (execution.reminder_due_at.present? && execution.reminder_due_at <= now)
  end

  def run
    @reminder_due_at = execution.reminder_due_at
    result = initial_result
    loop do
      result = case result.type
               when :continue then follow(result.handle)
               when :wait then park(result)
               when :delay then defer(result.seconds)
               when :finish then finish_or_next_branch(result.reason)
               end
      break unless result.is_a?(Flows::Result)
    end
  end

  def initial_result # rubocop:disable Metrics/CyclomaticComplexity
    case kind
    when 'start' then follow('out')
    when 'resume' then handler(current_node).on_resume
    when 'message' then next_reply_result || Flows::Result.wait(execution.waiting_for, due_at: execution.due_at)
    when 'timeout' then timeout_result
    when 'secretary_transferred' then handler(current_node).on_secretary_transferred(@input.slice(:by, :by_name))
    when 'subflow_done' then handler(current_node).on_subflow_done(@input[:status], @input[:flow_name])
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def current_node
    execution.flow_version.node(execution.current_node_id) || self.class.virtual_node(execution.current_node_id)
  end

  def handler(node)
    HANDLERS.fetch(node['type']).constantize.new(self, node)
  end

  def follow(handle)
    targets = version.targets_of(execution.current_node_id, handle)
    return unconnected(handle) if targets.empty?

    @steps += 1
    return Flows::Result.finish(:loop_limit) if @steps > MAX_STEPS

    queue_branches(targets.drop(1)) if parallel?
    enter(targets.first)
  end

  # A "Uma execução só" flow may split an output into parallel paths. They run one after the
  # other, like n8n: each path to its end (top one first), then the next one, and the run ends
  # with the last. The paths still to run are a stack in the context, so a path that splits
  # again runs its own paths before going back to the earlier ones.
  def parallel?
    @parallel = Flows::RunMode.once?(version.trigger) if @parallel.nil?
    @parallel
  end

  def queue_branches(nodes)
    return if nodes.empty?

    (execution.context['branches'] ||= []).concat(nodes.reverse.pluck('id'))
  end

  # An "Encerrar" that ends a path while others wait goes on with the next one.
  def finish_or_next_branch(reason)
    node = next_branch if reason == 'closed'
    return enter(node) if node

    reason.in?(%w[error loop_limit]) ? fail_with_note(reason) : finish(reason)
  end

  def next_branch
    id = Array(execution.context['branches']).pop
    id && version.node(id)
  end

  def enter(node)
    execution.current_node_id = node['id']
    execution.waiting_for = nil
    save_state!
    execution.log!('node_entered', node: node, node_name: node.dig('data', 'name'))
    handler(node).enter
  end

  def unconnected(handle)
    case handle
    when 'no_reply' then fallback_result(settings.dig('no_reply', 'fallback'), :no_reply)
    when 'transferred' then Flows::Result.finish(:secretary_transferred)
    else Flows::Result.finish(:error)
    end
  end

  # Waits; a reply wait first consumes a message the patient already sent meanwhile (e.g. while the
  # balloons went out), so it is answered instead of lost.
  def park(result)
    @steps = 0
    if %w[reply time].include?(result.wait_for) && (reply = next_reply_result)
      return reply
    end

    execution.assign_attributes(waiting_for: result.wait_for, due_at: result.due_at,
                                reminder_due_at: (@reminder_due_at if result.wait_for == 'reply'))
    save_state!(status: :waiting)
    execution.log!('waiting', node: current_node, waiting_for: result.wait_for, due_at: result.due_at&.to_i)
    after_parking(result.wait_for)
    broadcast
    nil
  end

  def after_parking(wait_for)
    # A message that landed between the check in park and the save found the execution busy.
    Flows::RunJob.perform_later(execution.id, 'kind' => 'message') if %w[reply time].include?(wait_for) && unread_message
    Flows::RunJob.perform_later(execution.context['subflow_execution_id'], 'kind' => 'start') if wait_for == 'subflow'
  end

  def defer(seconds)
    token = SecureRandom.hex(8)
    execution.context['resume_token'] = token
    save_state!(status: :running)
    Flows::RunJob.set(wait: seconds.seconds).perform_later(execution.id, 'kind' => 'resume', 'token' => token)
    nil
  end

  def finish(reason)
    Flows::FinishService.new(execution, reason).perform
    nil
  end

  def fail_with_note(reason)
    return finish(reason) if conversation.nil?

    note = I18n.t('flows.notes.error', flow_name: flow.name, locale: locale)
    Messages::MessageBuilder.new(nil, conversation, content: note, private: true,
                                                    content_attributes: { flow_execution_id: execution.id }).perform
    finish(reason)
  rescue StandardError
    finish(reason)
  end

  def unread_message
    return if conversation.nil?

    scope = conversation.messages.incoming.where(private: false)
    scope = scope.where('id > ?', execution.last_message_id) if execution.last_message_id
    scope.order(:id).detect { |message| !message.reaction? }
  end

  def next_reply_result
    message = unread_message
    message && handle_reply(message)
  end

  # Stop and restart words work in every block that waits for the patient.
  def handle_reply(message) # rubocop:disable Metrics/AbcSize
    execution.last_message_id = message.id
    execution.log!('reply_received', node: current_node, content: message.content.to_s.truncate(300))
    if Flows::Text.keyword_match?(message.content, settings['stop_keywords'], match: 'contains')
      return fallback_result(settings['stop_action'], :closed)
    end

    if Flows::Text.keyword_match?(message.content, settings['restart_keywords'])
      execution.current_node_id = 'start'
      execution.context['attempts'] = {}
      return Flows::Result.continue('out')
    end
    handler(current_node).on_reply(message)
  end # rubocop:enable Metrics/AbcSize

  def timeout_result # rubocop:disable Metrics/AbcSize
    return Flows::Result.finish(:expired) if execution.due_at.present? && execution.due_at < FlowExecution::DUE_WINDOW.ago

    reminder_due = execution.reminder_due_at.present? && execution.reminder_due_at <= Time.current
    if reminder_due && (execution.due_at.nil? || execution.due_at > Time.current)
      send_reminder
      return Flows::Result.wait(execution.waiting_for, due_at: execution.due_at)
    end
    handler(current_node).on_timeout
  end # rubocop:enable Metrics/AbcSize

  def send_reminder
    node = current_node
    (execution.context['reminded'] ||= {})[node['id']] = true
    @reminder_due_at = nil
    message = settings.dig('no_reply', 'reminder_message')
    send_message(node, content: Flows::Text.render(message, execution)) if message.present?
    execution.log!('reminder_sent', node: node)
  end

  # Writes the in-memory state only while this run still owns the execution.
  def save_state!(status: nil)
    attributes = execution.attributes.slice('current_node_id', 'waiting_for', 'due_at', 'reminder_due_at', 'context', 'last_message_id',
                                            'takeover', 'ai_enabled_before', 'conversation_id')
    attributes['status'] = FlowExecution.statuses.fetch(status.to_s) if status
    attributes['updated_at'] = Time.current
    updated = FlowExecution.where(id: execution.id, status: FlowExecution.statuses[:executing]).update_all(attributes) # rubocop:disable Rails/SkipsModelValidations
    raise Aborted if updated.zero?

    execution.status = status if status
  end

  def still_ours?
    FlowExecution.where(id: execution.id).pick(:status) == 'executing'
  end

  def broadcast
    Flows::Broadcast.perform(conversation) if conversation && execution.takeover?
  end

  def locale
    locale = execution.account.locale.presence
    I18n.available_locales.map(&:to_s).include?(locale) ? locale : I18n.default_locale
  end
end
# rubocop:enable Metrics/ClassLength
