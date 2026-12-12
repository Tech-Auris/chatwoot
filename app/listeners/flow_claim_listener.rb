# Keeps conversations and their flows in step. Runs in the SyncDispatcher, so a
# patient's message that starts a flow which talks to the patient is claimed
# (the AI turned off) before the message webhook is enqueued for n8n: never two
# bots answering. The blocks themselves run in Flows::RunJob. Flows started by
# other events go through their hidden automation rule (Flows::TriggerRuleSync).
class FlowClaimListener < BaseListener
  def message_created(event)
    message = event.data[:message]
    return if message.voice_call?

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

    conversation.flow_executions.conversational.find_each do |execution|
      if execution.with_secretary?
        secretary_transferred(execution, event.data[:performed_by]) if change == :off
      elsif change == :on
        Flows::FinishService.new(execution, :ai_enabled_elsewhere).perform
      end
    end
  end

  def conversation_resolved(event)
    conversation = event.data[:conversation]
    return unless watched?(conversation)
    return if event.data[:performed_by].is_a?(Flow)

    conversation.flow_executions.conversational.find_each { |execution| Flows::FinishService.new(execution, :resolved).perform }
  end

  # "Contato no pipeline": the contact entered or moved to a stage of a clinic pipeline, with or
  # without a conversation (the run opens one when it must message the patient).
  def pipeline_entry_updated(event)
    entry = event.data[:entry]
    account = entry.contact.account
    return unless account.feature_flow_builder?

    conversation = entry.contact.conversations.order(last_activity_at: :desc, id: :desc).first
    pipeline_flows(account, entry.pipeline_stage_id).each do |flow|
      Flows::StartService.new(flow: flow, conversation: conversation, contact: entry.contact, started_by: :trigger).perform
    end
  end

  private

  def watched?(conversation)
    conversation.account.feature_flow_builder? && !conversation.group_type_group?
  end

  def incoming(message, conversation)
    return if message.private? || message.reaction?

    conversation.flow_executions.waiting.where(waiting_for: %w[reply time]).pluck(:id).each do |id|
      Flows::RunJob.perform_later(id, 'kind' => 'message')
    end
    Flows::TriggerMatcher.new(conversation, message).matches.each do |flow|
      Flows::StartService.new(flow: flow, conversation: conversation, started_by: :trigger, message: message).perform
    end
  end

  # A human answer ends the run holding the conversation (AI stays off) and the runs parked on the
  # Secretária (AI untouched); the Secretária's own messages don't count.
  def outgoing(message, conversation)
    return if message.private? || message.sent_by_flow? || !message.human_reply?

    conversation.flow_executions.conversational.find_each do |execution|
      next if execution.with_secretary? && message.sender_type == 'User' && message.sender_id == Conversation.ai_user_id

      Flows::FinishService.new(execution, :human_replied).perform
    end
  end

  def pipeline_flows(account, stage_id)
    account.flows.live.where.not(published_version_id: nil).includes(:published_version).select do |flow|
      trigger = flow.published_version.trigger || {}
      trigger['type'] == 'pipeline_stage' && Array(trigger['pipeline_stage_ids']).map(&:to_i).include?(stage_id)
    end
  end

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
