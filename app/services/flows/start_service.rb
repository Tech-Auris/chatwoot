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
  PASS_THROUGH_TYPES = %w[condition schedule message].freeze
  REPLY_TYPES = %w[question menu template].freeze
  MAX_WALK = 20

  def initialize(flow:, started_by:, conversation: nil, contact: nil, version: nil, message: nil, payload: nil) # rubocop:disable Metrics/ParameterLists
    @flow = flow
    @conversation = conversation
    @contact = contact || conversation&.contact
    @started_by = started_by.to_s
    @version = version || flow.published_version
    @message = message
    @payload = payload
  end

  def perform
    reason = blocker
    return Result.new(nil, reason) if reason

    execution = Flows::Actor.as(@flow) { create_execution }
    return Result.new(nil, :busy) if execution.nil?

    Flows::RunJob.perform_later(execution.id, 'kind' => 'start')
    Flows::Broadcast.perform(@conversation) if execution.takeover?
    Result.new(execution, nil)
  end

  private

  def account
    @flow.account
  end

  def blocker # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    return :flag_disabled unless account.feature_flow_builder?
    return :group if @conversation&.group_type_group?
    return :deleted if @flow.deleted?
    return :not_published if @version.nil?

    :not_test_contact if @started_by == 'trigger' && @flow.testing? && !test_contact?
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def test_contact?
    labels = Array(@conversation&.label_list) + Array(@contact&.label_list)
    labels.include?(Flow::TEST_LABEL)
  end

  def create_execution
    execution = build
    return save_with_takeover(execution) if takes_over_now?

    execution.save!
    log_start(execution)
    execution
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
      type = node&.dig('type')
      return true if REPLY_TYPES.include?(type)
      return false unless PASS_THROUGH_TYPES.include?(type)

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

  def build # rubocop:disable Metrics/CyclomaticComplexity
    FlowExecution.new(account: account, flow: @flow, flow_version: @version, conversation: @conversation, contact: @contact,
                      started_by: @started_by, started_at: Time.current, status: :running, current_node_id: 'start',
                      ai_enabled_before: @conversation ? @conversation.ai_status_enabled? : true,
                      last_message_id: @message&.id || @conversation&.messages&.incoming&.maximum(:id),
                      context: { 'trigger_message_id' => @message&.id, 'answers' => {}, 'trigger' => @payload }.compact)
  end # rubocop:enable Metrics/CyclomaticComplexity

  def log_start(execution)
    execution.log!('started', flow_name: @flow.name, started_by: @started_by, trigger_type: @version.trigger['type'])
  end
end
