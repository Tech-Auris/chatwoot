class ActionService
  include EmailHelper

  def initialize(conversation)
    @conversation = conversation.reload
    @account = @conversation.account
  end

  def mute_conversation(_params)
    @conversation.mute!
  end

  def snooze_conversation(_params)
    @conversation.snoozed!
  end

  def resolve_conversation(_params)
    @conversation.resolved!
  end

  def open_conversation(_params)
    @conversation.open!
  end

  def pending_conversation(_params)
    @conversation.pending!
  end

  def change_status(status)
    @conversation.update!(status: status[0])
  end

  def change_priority(priority)
    @conversation.update!(priority: (priority[0] == 'nil' ? nil : priority[0]))
  end

  # AI toggles route through Conversation#set_ai_status! so accounts in legacy
  # label mode (agente-off) and accounts in attribute mode (ai_enabled column)
  # share a single entrypoint.
  def enable_ai(_params)
    @conversation.set_ai_status!(true)
  end

  def disable_ai(_params)
    @conversation.set_ai_status!(false)
  end

  def add_label(labels)
    return if labels.empty?

    @conversation.reload.add_labels(labels)
  end

  def assign_agent(agent_ids = [])
    return @conversation.update!(assignee_id: nil) if agent_ids[0] == 'nil'

    agent_ids = [last_responding_agent_id] if agent_ids[0] == 'last_responding_agent'
    return unless agent_belongs_to_inbox?(agent_ids)

    @agent = @account.users.find_by(id: agent_ids)
    return unless @agent.present? && @agent.confirmed?

    @conversation.update!(assignee_id: @agent.id)
  end

  def remove_label(labels)
    return if labels.empty?

    labels = @conversation.label_list - labels
    @conversation.update!(label_list: labels)
  end

  # Clears conversation custom attributes by key. Writing an empty value instead would leave the key
  # in the JSON, and on a list attribute that reads as unset on screen while hiding the delete
  # control, so an agent could no longer clear it by hand.
  def remove_custom_attribute(attribute_keys = [])
    keys = Array(attribute_keys).map(&:to_s)
    remaining = @conversation.custom_attributes.except(*keys)
    return if remaining.size == @conversation.custom_attributes.size

    @conversation.update!(custom_attributes: remaining)
  end

  # Fires marketing-conversion events (Meta CAPI / Google Ads) that the
  # operator wired to a specific `ConversionEvent` in Settings. `values` is
  # the array of conversion_event ids the automation rule picked; each id
  # short-circuits the trigger matching in TriggerConversionEventsService.
  def trigger_conversion_event(values = [])
    event_ids = Array(values).map(&:to_i).reject(&:zero?)
    return if event_ids.empty?

    ::Marketing::TriggerConversionEventsService.new(
      conversation: @conversation,
      trigger_type: 'automation_action',
      explicit_event_ids: event_ids
    ).perform
  end

  # Writes to Conversation.origem — the same column the sidebar dropdown and
  # the OriginAttributionService use. Passing 'nil' clears it (unlike the
  # auto-attribution service, an operator-triggered rule is allowed to
  # overwrite an existing value; the operator was explicit about wanting it).
  def assign_origem(values = [])
    incoming = values[0]
    @conversation.update!(origem: incoming == 'nil' ? nil : incoming)
  end

  # Moves the conversation to a funnel stage through the same service the board
  # uses, so the move lands in the stage history (as "Automação", no user) and
  # fires the stage's marketing conversions like a manual move. Already on that
  # stage → no-op, so a rule matching every new message doesn't pile up
  # repeated moves and conversion events. A stage that needs a loss reason
  # (Perdido) gets it as the second value.
  def move_to_funnel_stage(values = [])
    stage_id, loss_reason_id = Array(values)
    return if stage_id.to_i.zero? || @conversation.funnel_stage_id == stage_id.to_i

    ::Funnel::MoveConversationService.new(
      account: @conversation.account,
      conversation_display_id: @conversation.display_id,
      target_stage_id: stage_id.to_i,
      loss_reason_id: loss_reason_id.presence,
      source: 'automation'
    ).perform
  end

  # Puts the contact of the conversation on a stage of a clinic pipeline:
  # adds it to the pipeline (as "Automático", keeping the rule as the origin)
  # or moves the pass in progress. A contact whose last pass ended in Perdido
  # and who opted out of marketing only comes back by hand.
  def move_to_pipeline_stage(values = [])
    stage_id, loss_reason_id = Array(values)
    stage = PipelineStage.joins(:pipeline).merge(@conversation.account.pipelines.active).find_by(id: stage_id)
    return if stage.nil?

    entry = stage.pipeline.entries.open_entries.find_by(contact_id: @conversation.contact_id) || add_to_pipeline(stage)
    return if entry.nil?

    ::Pipelines::MoveEntryService.new(entry: entry, stage: stage, source: 'automation', loss_reason_id: loss_reason_id.presence).perform
  end

  def add_to_pipeline(stage)
    contact = @conversation.contact
    last_entry = stage.pipeline.entries.where(contact_id: contact.id).order(:created_at).last
    return if last_entry&.stage&.lost? && contact.marketing_opt_out?

    ::Pipelines::AddContactService.new(
      pipeline: stage.pipeline, contact: contact, stage: stage.open? ? stage : nil,
      source: :automatic, origin: @rule, event_source: 'automation'
    ).perform
  end

  def assign_team(team_ids = [])
    # Keep nil/0 handling for existing automation and macro payloads.
    should_unassign = team_ids.blank? || %w[nil 0].include?(team_ids[0].to_s)
    return @conversation.update!(team_id: nil) if should_unassign

    # check if team belongs to account only if team_id is present
    # if team_id is nil, then it means that the team is being unassigned
    return unless !team_ids[0].nil? && team_belongs_to_account?(team_ids)

    @conversation.update!(team_id: team_ids[0])
  end

  def remove_assigned_agent(_params)
    @conversation.update!(assignee_id: nil)
  end

  def remove_assigned_team(_params)
    @conversation.update!(team_id: nil)
  end

  def send_email_transcript(emails)
    return unless @account.email_transcript_enabled?

    emails = emails[0].gsub(/\s+/, '').split(',')

    emails.each do |email|
      break unless @account.within_email_rate_limit?

      email = parse_email_variables(@conversation, email)
      ConversationReplyMailer.with(account: @conversation.account).conversation_transcript(@conversation, email)&.deliver_later
      @account.increment_email_sent_count
    end
  end

  def create_scheduled_message(action_params)
    return if conversation_a_tweet?

    params = action_params.first&.with_indifferent_access || {}
    marketing = params[:marketing].to_s == 'true'
    return if marketing && @conversation.contact.marketing_opt_out?

    scheduled_message = build_scheduled_message(params, marketing)
    blob = scheduled_message_attachment_blob(params[:blob_id])
    scheduled_message.attachment.attach(blob) if blob.present?

    scheduled_message.save!
    dispatch_scheduled_message_created(scheduled_message)
  end

  private

  def build_scheduled_message(params, marketing)
    delay_minutes = params[:delay_minutes].to_i.clamp(1, AutomationRule::MAX_SCHEDULED_MESSAGE_DELAY_MINUTES)
    # "Depois de enviar, mover para a próxima etapa" also cancels the message if the contact leaves the stage.
    advance_on_send = params[:advance_on_send].to_s == 'true'

    @conversation.scheduled_messages.new(
      account: @account,
      inbox: @conversation.inbox,
      author: scheduled_message_author,
      content: params[:content],
      scheduled_at: delay_minutes.minutes.from_now,
      status: :pending,
      template_params: params[:template_params] || {},
      marketing: marketing,
      hold_on_reply: params[:hold_on_reply].to_s == 'true',
      advance_on_send: advance_on_send,
      watched_stage: params[:cancel_on_stage_exit].to_s == 'true' || advance_on_send ? scheduled_message_watched_stage : nil
    ).tap(&:move_into_business_hours)
  end

  # Only an automation knows which stage it was triggered for
  # (AutomationRules::ActionService).
  def scheduled_message_watched_stage; end

  def last_responding_agent_id
    @conversation.messages.outgoing.where(sender_type: 'User', private: false).last&.sender_id
  end

  def agent_belongs_to_inbox?(agent_ids)
    @conversation.inbox.assignable_agents.map(&:id).include?(agent_ids[0])
  end

  def team_belongs_to_account?(team_ids)
    @account.team_ids.include?(team_ids[0])
  end

  def conversation_a_tweet?
    return false if @conversation.additional_attributes.blank?

    @conversation.additional_attributes['type'] == 'tweet'
  end

  def scheduled_message_author
    Current.executed_by || Current.user
  end

  def scheduled_message_attachment_blob(blob_id)
    return if blob_id.blank?

    ActiveStorage::Blob.find_by(id: blob_id)
  end

  def dispatch_scheduled_message_created(scheduled_message)
    Rails.configuration.dispatcher.dispatch(
      Events::Types::SCHEDULED_MESSAGE_CREATED,
      Time.zone.now,
      scheduled_message: scheduled_message
    )
  end
end

ActionService.include_mod_with('ActionService')
