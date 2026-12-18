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
  # the Agendamento, as before. A move writes only funnel_stage_id, which
  # dispatches no conversation_updated, so it also arms the inactivity waits.
  def funnel_updated(event)
    conversation = event.data[:conversation]
    cancel_scheduled_messages_off_stage(conversation.scheduled_messages)
    run_funnel_rules(conversation, at: event.timestamp, event: event) { |rule| watches_agendamento?(rule) } unless performed_by_automation?(event)
    # A move writes only funnel_stage_id and dispatches no conversation_updated, so it arms the inactivity waits here.
    arm_inactivity(event)
  end

  # Clinic pipelines follow the contact, so the rules run on its latest
  # conversation. A contact without one has nowhere to act.
  def pipeline_entry_updated(event)
    entry = event.data[:entry]
    cancel_scheduled_messages_off_stage(ScheduledMessage.where(conversation: entry.contact.conversations))
    conversation = entry.contact.conversations.order(last_activity_at: :desc, id: :desc).first
    return if conversation.nil?

    run_funnel_rules(conversation, at: event.timestamp, event: event) { |rule| watches_pipeline?(rule, entry.pipeline_id) }
  end

  def message_created(event)
    process_message_event(event, 'message_created')
    arm_inactivity(event)
  end

  # Only rules whose trigger is "Message Edited" answer an edit: re-running message_created rules would
  # have an auto-reply answering a typo correction.
  def message_edited(event)
    process_message_event(event, 'message_edited')
    arm_inactivity(event)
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
      execute_rule(rule, message.conversation, message: message, event: event) if conditions_match.present?
    end
  end

  def process_conversation_event(event, event_name)
    return arm_inactivity(event) if performed_by_automation?(event)

    auto_reply_skip_events = %w[conversation_created conversation_opened]
    return if auto_reply_skip_events.include?(event_name) && ignore_auto_reply_event?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    rules = conversation_rules(event_name, account)
    return if rules.blank?

    rules.each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, conversation, { changed_attributes: changed_attributes }).perform
      execute_rule(rule, conversation, at: event.timestamp, event: event) if conditions_match.present?
    end
  end

  # A delayed conversation rule reads as "the conversation has been in this status for N minutes",
  # so a conversation created in that status must arm it too. Creation never dispatches
  # CONVERSATION_UPDATED, and both paths key the episode on the same status_changed_at, so a later
  # update arming the same episode is deduped by the unique index.
  def conversation_rules(event_name, account)
    rules = current_account_rules(event_name, account)
    return rules unless event_name == 'conversation_created'

    rules + current_account_rules('conversation_updated', account).where.not(execution_delay: nil)
  end

  # Delayed rules record a pending execution instead of acting; the sweep re-checks and
  # runs them at due time. Flag off means no arming and no immediate fallback — a delayed
  # message silently becoming instant is worse than skipping.
  def execute_rule(rule, conversation, message: nil, at: nil, event: nil)
    previous_depth = Current.flow_chain_depth
    return if event && own_flow_rule?(rule, event)

    if rule.execution_delay.present?
      return unless conversation.account.feature_enabled?('delayed_automations')

      AutomationRulePendingExecution.schedule(rule: rule, conversation: conversation, message: message, at: at)
    else
      # The flows this rule starts come after the flow that caused the event (ActionService resets Current).
      Current.flow_chain_depth = event&.data&.dig(:flow_chain_depth)
      ::AutomationRules::ActionService.new(rule, conversation.account, conversation).perform
    end
  ensure
    Current.flow_chain_depth = previous_depth
  end

  def run_funnel_rules(conversation, at:, event: nil, &)
    current_account_rules('funnel_updated', conversation.account).select(&).each do |rule|
      conditions_match = ::AutomationRules::ConditionsFilterService.new(rule, conversation).perform
      execute_rule(rule, conversation, at: at, event: event) if conditions_match.present?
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

  # A message is the commonest activity there is, and neither its arrival nor its edit dispatches a
  # conversation event: last_activity_at is written with update_columns on a create, and an edit
  # moves no conversation timestamp at all. A wait on inactivity is conversation-level, so it arms
  # from here or it would fire on a conversation somebody is writing in.
  # Who wrote it is handed over rather than filtered here: which automation's writing counts as the
  # conversation being alive is the wait's own question, and it is answered where it is asked. That
  # is also why a rule's own conversation event reaches this after the early return above: its
  # writing is no reason to run the rules again, but it is still activity, and a wait on silence
  # that already ran is terminal, so no sweep will read it. The arm is the only thing left that can.
  def arm_inactivity(event)
    message = event.data[:message]
    return if message && (message.activity? || message.auto_reply_email?)

    conversation = message&.conversation || event.data[:conversation]
    ::AutomationRules::InactivityArmingService.new(
      conversation, message: message, performed_by: event.data[:performed_by], at: event.timestamp
    ).perform
  end

  def performed_by_automation?(event)
    event.data[:performed_by].present? && event.data[:performed_by].instance_of?(AutomationRule)
  end

  # A flow's change runs the rules, so a flow can start another one, but never its own trigger again;
  # how far such a chain goes is Flows::StartService's call, from the depth the event carries.
  def own_flow_rule?(rule, event)
    performed_by = event.data[:performed_by]
    performed_by.is_a?(Flow) && rule.flow_id == performed_by.id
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
