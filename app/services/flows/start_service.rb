# Starts a run of a flow for a conversation, or for a contact without one
# (pipeline, scheduled and webhook triggers). Runs are background work and
# several can run on the same conversation, like the Automations.
#
# A run takes over the conversation (AI off) only to talk to the patient and
# wait for the answer (Menu, Pergunta, Template). When a patient's message
# starts a flow whose path reaches such a block right away (through blocks that
# only read data or send messages), the takeover happens here, synchronously
# inside the message (FlowClaimListener, SyncDispatcher), before the n8n
# webhook is enqueued: never two bots answering. Otherwise Flows::Runner takes
# over when the run gets there. Only one run holds a conversation; a start that
# needs it while another holds it is not started (logged on the holder).
class Flows::StartService
  Result = Struct.new(:execution, :reason) do
    def started? = execution.present?
  end
  PASS_THROUGH_TYPES = %w[condition schedule message template].freeze
  MAX_WALK = 20
  # Triggers that fire on the conversation's own changes, so flows can trigger each other.
  GUARDED_TRIGGERS = %w[event pipeline_stage].freeze
  START_LOCK_TTL = 30

  # `parent`: the run of "Executar fluxo" that called this flow, resumed when this run ends;
  # `held`: it held the conversation and gave it up just before, so this run starts holding it;
  # `enqueue: false`: the caller enqueues the run itself;
  # `inline: true`: a flow that never waits (FlowVersion#instant?) runs right here, in the caller's job.
  # The event gatilho uses it so a migrated rule keeps its timing: its actions (turning the AI off…)
  # land before the message reaches the n8n Secretária (WebhookListener runs after the rules).
  def initialize(flow:, started_by:, conversation: nil, contact: nil, version: nil, message: nil, payload: nil, # rubocop:disable Metrics/ParameterLists
                 parent: nil, held: false, enqueue: true, inline: false)
    @parent = parent
    @held = held
    @enqueue = enqueue
    @inline = inline
    @flow = flow
    @conversation = conversation
    @contact = contact || conversation&.contact
    @started_by = started_by.to_s
    @version = version || flow.published_version
    @message = message
    @payload = payload
    # "Executar fluxo" is chaining on purpose: the called flow keeps the caller's place.
    @chain_depth = parent ? parent.chain_depth : Current.flow_chain_depth.to_i + 1
  end

  def perform
    reason = blocker
    return Result.new(nil, reason) if reason

    @refused = nil
    execution = guarded { Flows::Actor.as(@flow, depth: @chain_depth) { create_execution } }
    return Result.new(nil, @refused || :busy) if execution.nil?

    run(execution) if @enqueue
    Flows::Broadcast.perform(@conversation) if execution.takeover?
    Result.new(execution, nil)
  end

  private

  # A start that can loop (an event, a pipeline move, "Iniciar fluxo") is at most the
  # CHAIN_LIMIT-th flow in a row (Flows::Actor), runs the flow once per conversation at a time, like
  # TriggerMatcher for message triggers, and counts towards the circuit breaker. Events run in
  # parallel jobs, so the check and the insert hold a lock.
  def guarded(&)
    return yield unless guarded?
    return refuse(:chain_limit) if @chain_depth > Flows::Actor::CHAIN_LIMIT

    with_start_lock do
      next refuse(:already_running) if running_here?
      next refuse(:loop_suspected) unless Flows::CircuitBreaker.new(@flow, @conversation).allow?

      yield
    end
  end

  def running_here?
    @conversation.present? && @conversation.flow_executions.unfinished.exists?(flow_id: @flow.id)
  end

  def guarded?
    @started_by == 'automation' || (@started_by == 'trigger' && GUARDED_TRIGGERS.include?(@version.trigger['type']))
  end

  def with_start_lock
    return yield if @conversation.nil?

    key = format(Redis::RedisKeys::FLOW_START_LOCK, flow_id: @flow.id, conversation_id: @conversation.id)
    token = SecureRandom.hex(8)
    return refuse(:already_running) unless Redis::Alfred.set(key, token, nx: true, ex: START_LOCK_TTL)

    begin
      yield
    ensure
      Redis::Alfred.delete_if_equals(key, token)
    end
  end

  def refuse(reason)
    @refused = reason
    nil
  end

  def run(execution)
    return Flows::RunJob.perform_now(execution.id, 'kind' => 'start') if @inline && @version.instant?

    Flows::RunJob.perform_later(execution.id, 'kind' => 'start')
  end

  def account
    @flow.account
  end

  def blocker # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    return :flag_disabled unless account.feature_flow_builder?
    return :group if @conversation&.group_type_group?
    return :deleted if @flow.deleted?
    return :archived if @flow.archived?
    return :not_published if @version.nil?
    return :paused if guarded? && !Flow.live.exists?(@flow.id)

    :not_test_contact if @started_by == 'trigger' && @flow.testing? && !test_contact?
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def test_contact?
    labels = Array(@conversation&.label_list) + Array(@contact&.label_list)
    labels.include?(Flow::TEST_LABEL)
  end

  def create_execution
    execution = build
    return save_with_takeover(execution) if takes_over_now?

    execution.assign_attributes(takeover: true, ai_enabled_before: @parent.ai_enabled_before) if @held
    execution.save!
    log_start(execution)
    execution
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # The conversation row is locked so two simultaneous starts can't both take it over.
  def save_with_takeover(execution)
    Conversation.transaction do
      Conversation.lock.find(@conversation.id)
      holder = @conversation.flow_executions.unfinished.find_by(takeover: true)
      next ignore(holder) if holder

      execution.assign_attributes(takeover: true, ai_enabled_before: @conversation.reload.ai_status_enabled?)
      execution.save!
      log_start(execution)
      take_ai(execution)
      execution
    end
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def ignore(holder)
    holder.log!('start_ignored', flow_name: @flow.name, reason: 'busy')
    nil
  end

  def take_ai(execution)
    return unless execution.ai_enabled_before?

    @conversation.set_ai_status!(false)
    execution.log!('ai_disabled')
  end

  # A patient's message starting a flow that goes straight to a block waiting for the answer.
  def takes_over_now?
    return false unless @message&.incoming? && @conversation

    probe = build
    node = @version.target_of('start', 'out')
    MAX_WALK.times do
      return true if Flows::GraphValidator.waits_for_reply?(node)
      return false unless PASS_THROUGH_TYPES.include?(node&.dig('type'))

      node = @version.target_of(node['id'], next_handle(node, probe))
    end
    false
  end

  def next_handle(node, probe)
    case node['type']
    when 'condition' then Flows::Nodes::ConditionNode.choose(probe, node['data'] || {}).first
    when 'schedule' then Flows::Nodes::ScheduleNode.choose(@conversation.inbox, node['data'] || {}).first
    else 'out'
    end
  end

  def build
    FlowExecution.new(account: account, flow: @flow, flow_version: @version, conversation: @conversation, contact: @contact,
                      started_by: @started_by, started_at: Time.current, status: :running, current_node_id: 'start',
                      ai_enabled_before: @conversation ? @conversation.ai_status_enabled? : true,
                      last_message_id: @message&.id || @conversation&.messages&.incoming&.maximum(:id),
                      context: initial_context)
  end # rubocop:enable Metrics/CyclomaticComplexity

  def initial_context
    context = { 'trigger_message_id' => @message&.id, 'answers' => {}, 'trigger' => @payload }
    context['chain_depth'] = @chain_depth if @chain_depth > 1
    if @parent
      context['parent_execution_id'] = @parent.id
      context['depth'] = @parent.context['depth'].to_i + 1
    end
    context.compact
  end

  def log_start(execution)
    execution.log!('started', flow_name: @flow.name, started_by: @started_by, trigger_type: @version.trigger['type'])
  end
end
