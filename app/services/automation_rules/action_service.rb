class AutomationRules::ActionService < ActionService
  def initialize(rule, account, conversation)
    super(conversation)
    @rule = rule
    @account = account
    Current.executed_by = rule
  end

  def perform
    # The listener runs outside a controller, so `I18n.locale` defaults to
    # `:en`. Without this wrapper every activity message generated as a
    # side effect of the rule (assignee/team/label/ai-status) gets persisted
    # in English regardless of the account's configured language.
    I18n.with_locale(account_locale) do
      @rule.actions.each do |action|
        @conversation.reload
        action = action.with_indifferent_access
        begin
          send(action[:action_name], action[:action_params])
        rescue StandardError => e
          ChatwootExceptionTracker.new(e, account: @account).capture_exception
        end
      end
    end
  ensure
    Current.reset
  end

  private

  # The stage of the rule's "Etapa do funil" condition the contact is on now.
  def scheduled_message_watched_stage
    pipeline_stage_ids = @rule.condition_stage_ids('pipeline_stage_id')
    entry = @conversation.contact.pipeline_entries.open_entries.find_by(pipeline_stage_id: pipeline_stage_ids) if pipeline_stage_ids.any?
    return entry.stage if entry

    @conversation.funnel_stage if @rule.condition_stage_ids('funnel_stage_id').include?(@conversation.funnel_stage_id)
  end

  def account_locale
    locale = @account&.locale.presence
    return I18n.default_locale unless locale

    I18n.available_locales.map(&:to_s).include?(locale) ? locale : I18n.default_locale
  end

  def send_attachment(blob_ids)
    return if conversation_a_tweet?

    return unless @rule.files.attached?

    blobs = ActiveStorage::Blob.where(id: blob_ids)

    return if blobs.blank?

    params = { content: nil, private: false, attachments: blobs }
    Messages::MessageBuilder.new(nil, @conversation, params).perform
  end

  # "Iniciar fluxo". The hidden rule of a flow's "Evento" trigger (Flows::TriggerRuleSync) starts its
  # own flow through here too, as the flow's trigger.
  def start_flow(flow_ids)
    return unless @account.feature_flow_builder?

    flow = @account.flows.live.find_by(id: Array(flow_ids).first)
    return if flow.nil?

    started_by = @rule.flow_id == flow.id ? :trigger : :automation
    Flows::StartService.new(flow: flow, conversation: @conversation, started_by: started_by, inline: true).perform
  end

  def send_webhook_event(webhook_url)
    payload = @conversation.webhook_data.merge(event: "automation_event.#{@rule.event_name}")
    WebhookJob.perform_later(webhook_url[0], payload, secret: AutomationRules::WebhookSecret.value)
  end

  # `[text, template_params, { marketing: true }]`: the template is a fallback,
  # sent only when WhatsApp Cloud would refuse the text (24h window closed). A
  # marketing message is not sent to a contact who opted out of marketing.
  def send_message(message)
    return if conversation_a_tweet?
    return if marketing_option?(message[2]) && @conversation.contact.marketing_opt_out?

    params = { content: message[0], private: false, content_attributes: { automation_rule_id: @rule.id } }
    params[:template_params] = message[1] if message[1].present? && @conversation.requires_whatsapp_template?
    Messages::MessageBuilder.new(nil, @conversation, params).perform
  end

  def marketing_option?(options)
    options.is_a?(Hash) && options.with_indifferent_access[:marketing].to_s == 'true'
  end

  def add_private_note(message)
    return if conversation_a_tweet?

    params = { content: message[0], private: true, content_attributes: { automation_rule_id: @rule.id } }
    Messages::MessageBuilder.new(nil, @conversation.reload, params).perform
  end

  def send_email_to_team(params)
    teams = @account.teams.where(id: params[0][:team_ids])

    teams.each do |team|
      break unless @account.within_email_rate_limit?

      TeamNotifications::AutomationNotificationMailer.conversation_creation(@conversation, team, params[0][:message])&.deliver_now
      @account.increment_email_sent_count
    end
  end

  def scheduled_message_attachment_blob(blob_id)
    return if blob_id.blank?

    attachment = @rule.files.find { |file| file.blob_id == blob_id.to_i }
    attachment&.blob
  end
end
