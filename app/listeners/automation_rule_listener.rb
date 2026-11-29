class AutomationRuleListener < BaseListener
  def conversation_updated(event)
    process_conversation_event(event, 'conversation_updated')
  end

  def conversation_created(event)
    process_conversation_event(event, 'conversation_created')
  end

  def conversation_opened(event)
    process_conversation_event(event, 'conversation_opened')
  end

  def conversation_resolved(event)
    process_conversation_event(event, 'conversation_resolved')
  end

  # "Funil atualizado" covers every funnel: `funnel.updated` when a
  # conversation moves on the Agendamento, `pipeline_entry.updated` when a
  # contact enters or moves on a clinic pipeline. A stage condition checks where
  # the contact is, not where it just went, so each move only runs the rules
  # that watch the funnel that moved; a rule without a stage condition watches
  # the Agendamento, as before.
  def funnel_updated(event)
    conversation = event.data[:conversation]
    cancel_scheduled_messages_off_stage(conversation.scheduled_messages)
    return if performed_by_automation?(event)

    run_funnel_rules(conversation) { |rule| watches_agendamento?(rule) }
  end

  # Clinic pipelines follow the contact, so the rules run on its latest
  # conversation. A contact without one has nowhere to act.
  def pipeline_entry_updated(event)
    entry = event.data[:entry]
    cancel_scheduled_messages_off_stage(ScheduledMessage.where(conversation: entry.contact.conversations))
    conversation = entry.contact.conversations.order(last_activity_at: :desc, id: :desc).first
    return if conversation.nil?

    run_funnel_rules(conversation) { |rule| watches_pipeline?(rule, entry.pipeline_id) }
  end

  def message_created(event)
    process_message_event(event, 'message_created')
  end

  # Only rules whose trigger is "Message Edited" answer an edit: re-running message_created rules would
  # have an auto-reply answering a typo correction.
  def message_edited(event)
    process_message_event(event, 'message_edited')
  end

  private

  def process_message_event(event, event_name)
    message = event.data[:message]

    return if ignore_message_created_event?(event)

    account = message.try(:account)
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?(event_name, account)

    rules = current_account_rules(event_name, account)

    rules.each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, message.conversation,
                                                                        { message: message, changed_attributes: changed_attributes }).perform
      ::AutomationRules::ActionService.new(rule, account, message.conversation).perform if conditions_match.present?
    end
  end

  def process_conversation_event(event, event_name)
    return if performed_by_automation?(event)

    auto_reply_skip_events = %w[conversation_created conversation_opened]
    return if auto_reply_skip_events.include?(event_name) && ignore_auto_reply_event?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?(event_name, account)

    rules = current_account_rules(event_name, account)

    rules.each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, conversation, { changed_attributes: changed_attributes }).perform
      AutomationRules::ActionService.new(rule, account, conversation).perform if conditions_match.present?
    end
  end

  def run_funnel_rules(conversation, &)
    current_account_rules('funnel_updated', conversation.account).select(&).each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, conversation).perform
      ::AutomationRules::ActionService.new(rule, conversation.account, conversation).perform if conditions_match.present?
    end
  end

  def watches_agendamento?(rule)
    stage_keys = Array(rule.conditions).pluck('attribute_key') & %w[funnel_stage_id pipeline_stage_id]
    stage_keys.empty? || stage_keys.include?('funnel_stage_id')
  end

  def watches_pipeline?(rule, pipeline_id)
    stage_ids = rule.condition_stage_ids('pipeline_stage_id')
    stage_ids.any? && PipelineStage.exists?(id: stage_ids, pipeline_id: pipeline_id)
  end

  # Messages an automation scheduled with "cancel if the contact leaves the
  # stage" are canceled as soon as the contact moves off that stage.
  def cancel_scheduled_messages_off_stage(scheduled_messages)
    scheduled_messages.pending.where.not(watched_stage_id: nil).find_each do |scheduled_message|
      scheduled_message.cancel_for_left_stage! if scheduled_message.left_watched_stage?
    end
  end

  def rule_present?(event_name, account)
    return false if account.blank?

    current_account_rules(event_name, account).any?
  end

  def current_account_rules(event_name, account)
    AutomationRule.where(
      event_name: event_name,
      account_id: account.id,
      active: true
    )
  end

  def performed_by_automation?(event)
    event.data[:performed_by].present? && event.data[:performed_by].instance_of?(AutomationRule)
  end

  def ignore_auto_reply_event?(event)
    conversation = event.data[:conversation]
    conversation.additional_attributes['auto_reply'].present?
  end

  def ignore_message_created_event?(event)
    message = event.data[:message]
    performed_by_automation?(event) || message.activity? || message.auto_reply_email?
  end
end
