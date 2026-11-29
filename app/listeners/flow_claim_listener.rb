# Keeps conversations and their flow in step. Runs in the SyncDispatcher, so a
# patient's message is claimed (and the AI turned off, or the execution parked
# straight on the Secretária) before the message webhook is enqueued for n8n:
# never two bots answering. The blocks themselves run in Flows::RunJob.
class FlowClaimListener < BaseListener
  def message_created(event)
    message = event.data[:message]
    conversation = message.conversation
    return unless watched?(conversation)

    if message.incoming?
      incoming(message, conversation)
    elsif message.outgoing?
      outgoing(message, conversation)
    end
  end

  def conversation_updated(event) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    conversation = event.data[:conversation]
    return unless watched?(conversation)
    return if event.data[:performed_by].is_a?(Flow)

    change = ai_change(conversation, event.data[:changed_attributes] || {})
    return if change.nil?

    execution = conversation.active_flow_execution
    return if execution.nil?

    if execution.with_secretary?
      secretary_transferred(execution, event.data[:performed_by]) if change == :off
    elsif change == :on
      Flows::FinishService.new(execution, :ai_enabled_elsewhere).perform
    end
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def conversation_resolved(event)
    conversation = event.data[:conversation]
    return unless watched?(conversation)
    return if event.data[:performed_by].is_a?(Flow)

    execution = conversation.active_flow_execution
    Flows::FinishService.new(execution, :resolved).perform if execution
  end

  private

  def watched?(conversation)
    conversation.account.feature_flow_builder? && !conversation.group_type_group?
  end

  def incoming(message, conversation)
    return if message.private? || message.reaction?

    execution = conversation.active_flow_execution
    if execution.nil? || execution.with_secretary?
      start_by_trigger(message, conversation, preempt: execution.present?)
    elsif execution.waiting?
      Flows::RunJob.perform_later(execution.id, 'kind' => 'message')
    end
    # running/executing: the runner pulls the message when it next waits for a reply.
  end

  def start_by_trigger(message, conversation, preempt:)
    flow = Flows::TriggerMatcher.new(conversation, message, preempt: preempt).match
    Flows::StartService.new(flow: flow, conversation: conversation, started_by: :trigger, message: message).perform if flow
  end

  # A human answer ends the flow. On the Secretária block only an agent counts (not the
  # Secretária herself), and the AI is left as it is.
  def outgoing(message, conversation) # rubocop:disable Metrics/CyclomaticComplexity
    return if message.private? || message.sent_by_flow? || !message.human_reply?

    execution = conversation.active_flow_execution
    return if execution.nil?
    return if execution.with_secretary? && message.sender_type == 'User' && message.sender_id == Conversation.ai_user_id

    Flows::FinishService.new(execution, :human_replied).perform
  end # rubocop:enable Metrics/CyclomaticComplexity

  def secretary_transferred(execution, performed_by)
    by = case performed_by
         when AutomationRule then 'automation'
         when nil then Current.user.present? && Current.user.id != Conversation.ai_user_id ? 'agent' : 'n8n'
         else 'system'
         end
    Flows::RunJob.perform_later(execution.id, 'kind' => 'secretary_transferred', 'by' => by,
                                              'by_name' => (by == 'agent' ? Current.user&.name : performed_by.try(:name)))
  end

  def ai_change(conversation, changes) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    if conversation.account.ai_status_uses_attribute?
      before, after = changes['ai_enabled']
      return if before.nil? || before == after

      after ? :on : :off
    else
      before, after = changes['cached_label_list']
      return if before.nil?

      had_off = before.to_s.split(',').map(&:strip).include?('agente-off')
      has_off = after.to_s.split(',').map(&:strip).include?('agente-off')
      return if had_off == has_off

      has_off ? :off : :on
    end
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
end
