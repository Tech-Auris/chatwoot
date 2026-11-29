# Puts a conversation into a flow. Runs synchronously inside the patient's
# message (FlowClaimListener, SyncDispatcher), before the n8n webhook is
# enqueued, so the AI decision is already taken when the Secretária sees it.
#
# - One unfinished execution per conversation: another one in progress wins
#   (logged as "não iniciado"), except one parked on the Secretária, which is
#   replaced (`replaced`).
# - Shortcut: when the Início leads straight to the Secretária through blocks
#   that only read (Condição, Tabela de horários) and she can answer, the
#   execution is born parked on her and the AI is not touched — the default
#   "Atendimento" flow behaves exactly like an account without flows. When she
#   can't and her output is unconnected, nothing is created at all.
# - Otherwise the AI is turned off (remembering it) and Flows::RunJob runs the blocks.
class Flows::StartService
  Result = Struct.new(:execution, :reason) do
    def started? = execution.present?
  end
  SHORTCUT_TYPES = %w[condition schedule].freeze
  MAX_SHORTCUT_STEPS = 20

  def initialize(flow:, conversation:, started_by:, version: nil, message: nil)
    @flow = flow
    @conversation = conversation
    @started_by = started_by.to_s
    @version = version || flow.published_version
    @message = message
  end

  def perform
    reason = blocker
    return Result.new(nil, reason) if reason

    outcome = nil
    # The conversation handed in may carry unsaved state (a message callback), so lock a fresh row.
    Conversation.transaction do
      Conversation.lock.find(@conversation.id)
      outcome = start_locked
    end
    Flows::RunJob.perform_later(outcome.execution.id, 'kind' => 'start') if outcome.execution&.running?
    Flows::Broadcast.perform(@conversation) if outcome.started?
    outcome
  rescue ActiveRecord::RecordNotUnique
    Result.new(nil, :busy)
  end

  private

  def blocker
    return :flag_disabled unless @conversation.account.feature_flow_builder?
    return :group if @conversation.group_type_group?
    return :deleted if @flow.deleted?

    :not_published if @version.nil?
  end

  def start_locked
    current = @conversation.flow_executions.unfinished.first
    return ignore(current) if current && !current.with_secretary?

    Flows::FinishService.new(current, :replaced).perform if current
    execution = Flows::Actor.as(@flow) { create_execution }
    link_replacement(current, execution) if current && execution
    Result.new(execution, execution ? nil : :secretary_unavailable)
  end

  def ignore(current)
    current.log!('start_ignored', flow_name: @flow.name, reason: 'busy')
    Result.new(nil, :busy)
  end

  def create_execution
    ai_before = @conversation.ai_status_enabled?
    secretary = secretary_on_the_way
    if secretary
      allowed = ai_before && @conversation.secretary_can_answer?
      return parked_on_secretary(secretary, ai_before) if allowed && secretary.dig('data', 'message').blank?
      return if !allowed && !@version.connected?(secretary['id'], 'transferred')
    end
    take_over(ai_before)
  end

  def take_over(ai_before)
    execution = build(status: :running, current_node_id: 'start', ai_enabled_before: ai_before)
    execution.save!
    log_start(execution)
    if ai_before
      @conversation.set_ai_status!(false)
      execution.log!('ai_disabled')
    end
    execution
  end

  def parked_on_secretary(secretary, ai_before)
    execution = build(status: :waiting, waiting_for: 'secretary', current_node_id: secretary['id'], ai_enabled_before: ai_before)
    execution.save!
    log_start(execution)
    execution.log!('secretary_direct', node: secretary)
    note = secretary.dig('data', 'note')
    if note.present?
      Messages::MessageBuilder.new(nil, @conversation, content: Flows::Text.render(note, execution), private: true,
                                                       content_attributes: { flow_execution_id: execution.id }).perform
    end
    execution
  end

  def build(**attributes)
    FlowExecution.new(account: @conversation.account, flow: @flow, flow_version: @version, conversation: @conversation,
                      contact: @conversation.contact, started_by: @started_by, started_at: Time.current,
                      last_message_id: @message&.id || @conversation.messages.incoming.maximum(:id),
                      context: { 'trigger_message_id' => @message&.id, 'answers' => {} }, **attributes)
  end

  def log_start(execution)
    execution.log!('started', flow_name: @flow.name, started_by: @started_by, trigger_type: @version.trigger['type'])
  end

  def link_replacement(previous, execution)
    previous.update_columns(replaced_by_id: execution.id) # rubocop:disable Rails/SkipsModelValidations
    previous.log!('replaced', new_flow_name: @flow.name, started_by: @started_by)
    execution.log!('replaced_previous', previous_flow_name: previous.flow.name)
  end

  # Walks from the Início through the blocks that only read data; the Secretária block when
  # that is where the patient lands right away.
  def secretary_on_the_way
    probe = build(status: :running)
    node = @version.target_of('start', 'out')
    MAX_SHORTCUT_STEPS.times do
      return node if node&.dig('type') == 'secretary'
      return unless SHORTCUT_TYPES.include?(node&.dig('type'))

      handle, = if node['type'] == 'condition'
                  Flows::Nodes::ConditionNode.choose(probe, node['data'] || {})
                else
                  Flows::Nodes::ScheduleNode.choose(@conversation.inbox, node['data'] || {})
                end
      node = @version.target_of(node['id'], handle)
    end
    nil
  end
end
