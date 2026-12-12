class Webhooks::WhatsappEventsJob < MutexApplicationJob
  # Bumped from :low to :high so that interactive WhatsApp flows survive a
  # backed-up Sidekiq: a QR pairing waits on a `connection: open` webhook,
  # an operator waits on an incoming customer message, and both used to
  # queue behind whatever was sitting in the higher-priority queues. Pairs
  # the inbound flow with SendReplyJob, which already lives on :high.
  queue_as :high

  # Template webhooks and the service that applies each one.
  TEMPLATE_EVENT_SERVICES = {
    'message_template_status_update' => 'Whatsapp::TemplateStatusUpdateService',
    'message_template_quality_update' => 'Whatsapp::TemplateQualityUpdateService'
  }.freeze

  # Coexistence contacts and chat history, and the service that imports each.
  COEXISTENCE_SYNC_SERVICES = {
    'history' => 'Whatsapp::CloudHistoryImportService',
    'smb_app_state_sync' => 'Whatsapp::CloudContactsSyncService'
  }.freeze

  # Retry budget (19 × 2s = 38s) must exceed the 30s lock TTL set in `perform`, otherwise
  # a webhook that arrives just after the lock is acquired can exhaust retries before the
  # holder finishes and silently drop its message.
  retry_on LockAcquisitionError, wait: 2.seconds, attempts: 20

  # Race condition: `messages.update` can arrive before `SendReplyJob` has
  # persisted the `source_id` of the outgoing message. The controller's
  # `perform_sync` already handles this for webhooks delivered with
  # `awaitResponse: true`; this `retry_on` covers the async path, where the
  # webhook lands straight on Sidekiq without going through the controller
  # rescue.
  #
  # When the four retries are exhausted, the source_id will not show up:
  # this is almost always an outgoing echo whose `messages.upsert` event
  # was lost (agent sent from the WhatsApp app directly, baileys-api blip),
  # so the status update has no record to attach to. We swallow it with an
  # info log instead of letting it pile up in DeadSet — the real "Chatwoot
  # sent and lost source_id" cases are surfaced by the `Não confirmadas 24h`
  # column on the inbox status report, not by these dead jobs.
  retry_on Whatsapp::BaileysHandlers::MessagesUpdate::MessageNotFoundError,
           wait: 10.seconds,
           attempts: 4 do |_job, error|
    Rails.logger.info(
      "[whatsapp] discarding messages.update for unknown source_id after retries: #{error.message}"
    )
  end

  def perform(params = {})
    return handle_template_event(params) if template_event?(params)

    channel = find_channel_from_whatsapp_business_payload(params)

    if channel_is_inactive?(channel)
      Rails.logger.warn("Inactive WhatsApp channel: #{channel&.phone_number || "unknown - #{params[:phone_number]}"}")
      return
    end

    return handle_coexistence_sync(channel, params) if coexistence_sync_event?(params)

    sender_id = contact_sender_id(params)
    return process_events(channel, params) if sender_id.blank?

    # Album uploads arrive as separate concurrent webhooks. Serialize per (inbox, contact)
    # so the first webhook creates the conversation and the rest append to it.
    # 30s TTL covers the attachment download + transaction — the default 1s expires
    # mid-processing and lets a concurrent webhook re-acquire before the first commit.
    key = format(::Redis::Alfred::WHATSAPP_MESSAGE_MUTEX, inbox_id: channel.inbox.id, sender_id: sender_id)
    with_lock(key, 30.seconds) do
      process_events(channel, params)
    end
  end

  def process_events(channel, params)
    if message_echo_event?(params)
      # Echoes come from Meta, for WhatsApp Cloud numbers only (signed there).
      # On a Baileys / Z-API number the payload can only be forged — and it
      # would skip that provider's token check, planting "sent by the business"
      # messages the AI then reads as history.
      return unless channel.provider == 'whatsapp_cloud'

      handle_message_echo(channel, params)
    else
      handle_message_events(channel, params)
    end
  end

  # Detects if the webhook is an SMB message echo event (message sent from WhatsApp Business app)
  # This is part of WhatsApp coexistence feature where businesses can respond from both
  # Chatwoot and the WhatsApp Business app, with messages synced to Chatwoot.
  #
  # Regular message payload (field: "messages"):
  # {
  #   "entry": [{
  #     "changes": [{
  #       "field": "messages",
  #       "value": {
  #         "contacts": [{ "wa_id": "919745786257", "profile": { "name": "Customer" } }],
  #         "messages": [{ "from": "919745786257", "id": "wamid...", "text": { "body": "Hello" } }]
  #       }
  #     }]
  #   }]
  # }
  #
  # Echo message payload (field: "smb_message_echoes"):
  # {
  #   "entry": [{
  #     "changes": [{
  #       "field": "smb_message_echoes",
  #       "value": {
  #         "message_echoes": [{ "from": "971545296927", "to": "919745786257", "id": "wamid...", "text": { "body": "Hi" } }]
  #       }
  #     }]
  #   }]
  # }
  #
  # Key differences:
  # - field: "smb_message_echoes" instead of "messages"
  # - message_echoes[] instead of messages[]
  # - "from" is the business number, "to" is the contact (reversed from regular messages)
  # - No "contacts" array in echo payload
  def message_echo_event?(params)
    params.dig(:entry, 0, :changes, 0, :field) == 'smb_message_echoes'
  end

  def handle_message_echo(channel, params)
    Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params, outgoing_echo: true).perform
  end

  def handle_message_events(channel, params)
    return handle_call_events(channel, params) if call_event?(channel, params)
    return handle_call_permission_reply(channel, params) if call_permission_reply?(channel, params)

    case channel.provider
    when 'whatsapp_cloud'
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform
    when 'baileys'
      Whatsapp::IncomingMessageBaileysService.new(inbox: channel.inbox, params: params).perform
    when 'zapi'
      Whatsapp::IncomingMessageZapiService.new(inbox: channel.inbox, params: params).perform
    else
      Whatsapp::IncomingMessageService.new(inbox: channel.inbox, params: params).perform
    end
  end

  private

  # Call webhooks are signed by Meta, so only an official (Cloud) number can receive them.
  def call_event?(channel, params)
    channel.provider == 'whatsapp_cloud' && params.dig(:entry, 0, :changes, 0, :field) == 'calls'
  end

  def call_permission_reply?(channel, params)
    channel.provider == 'whatsapp_cloud' &&
      params.dig(:entry, 0, :changes, 0, :value, :messages, 0, :interactive, :type) == 'call_permission_reply'
  end

  # Per-call mutex so connect/status/terminate for the same call serialize across
  # batches. Meta delivers two payload shapes under field=calls:
  #   - value.calls[]    → event-based (connect, terminate)
  #   - value.statuses[] → status-based (RINGING, ACCEPTED), the real pickup signal for outbound
  def handle_call_events(channel, params)
    value = params.dig(:entry, 0, :changes, 0, :value) || {}

    Array(value[:calls]).each do |call_payload|
      with_call_lock(channel, call_payload[:id]) do
        Whatsapp::IncomingCallService.new(inbox: channel.inbox, params: { calls: [call_payload] }).perform
      end
    end

    Array(value[:statuses]).each do |status_payload|
      next unless status_payload[:type] == 'call'

      with_call_lock(channel, status_payload[:id]) do
        Whatsapp::IncomingCallService.new(inbox: channel.inbox, params: { statuses: [status_payload] }).perform
      end
    end
  end

  def with_call_lock(channel, call_id, &)
    lock_key = format(::Redis::Alfred::WHATSAPP_MESSAGE_MUTEX, inbox_id: channel.inbox.id, sender_id: "call:#{call_id}")
    with_lock(lock_key, 30.seconds, &)
  end

  def handle_call_permission_reply(channel, params)
    Whatsapp::CallPermissionReplyService.new(inbox: channel.inbox, params: params).perform
  end

  def coexistence_sync_event?(params)
    COEXISTENCE_SYNC_SERVICES.key?(params.dig(:entry, 0, :changes, 0, :field).to_s)
  end

  # Signed by Meta, so only an official (Cloud) number can receive them.
  def handle_coexistence_sync(channel, params)
    return unless channel.provider == 'whatsapp_cloud'

    value = params.dig(:entry, 0, :changes, 0, :value) || {}
    COEXISTENCE_SYNC_SERVICES[params.dig(:entry, 0, :changes, 0, :field).to_s].constantize.new(inbox: channel.inbox, value: value).perform
  end

  # Echo payloads reverse the fields — `from` is the business number and `to` is the contact.
  # Returns nil for status-only webhooks so they bypass the lock.
  def contact_sender_id(params)
    value = params.dig(:entry, 0, :changes, 0, :value) || params
    message = (value[:messages] || value[:message_echoes])&.first
    return if message.blank?

    message[:to] || message[:from]
  end

  def channel_is_inactive?(channel)
    return true if channel.blank?
    return true if channel.reauthorization_required?
    return true unless channel.account.receives_messages?

    false
  end

  def find_channel_by_url_param(params)
    return unless params[:phone_number]

    Channel::Whatsapp.find_by(phone_number: params[:phone_number])
  end

  def find_channel_from_whatsapp_business_payload(params)
    # for the case where facebook cloud api support multiple numbers for a single app
    # https://github.com/chatwoot/chatwoot/issues/4712#issuecomment-1173838350
    # we will give priority to the phone_number in the payload
    return get_channel_from_wb_payload(params) if params[:object] == 'whatsapp_business_account'

    find_channel_by_url_param(params)
  end

  # Template webhooks (status and quality changes) arrive per-WABA, not
  # per-phone. They have no `metadata.display_phone_number`, so the regular
  # channel lookup returns nil and the event would be silently dropped. Route
  # them early to the dedicated service, matching every Cloud channel that
  # shares this WABA id (a WABA can host multiple phones — each one keeps its
  # own `message_templates` cache).
  def template_event?(params)
    return false unless params[:object].to_s == 'whatsapp_business_account'

    TEMPLATE_EVENT_SERVICES.key?(params.dig(:entry, 0, :changes, 0, :field).to_s)
  end

  # Meta delivers these to the callback URL of an official (Cloud) number on
  # the same WABA, where the Meta signature is checked. Arriving on a Baileys /
  # Z-API number's URL, or naming another WABA, the payload can only be forged:
  # it would flip any clinic's templates to approved or rejected.
  def handle_template_event(params)
    waba_id = params.dig(:entry, 0, :id).to_s
    event_value = params.dig(:entry, 0, :changes, 0, :value) || {}
    return unless template_status_from_official_number?(params[:phone_number], waba_id)

    service = TEMPLATE_EVENT_SERVICES[params.dig(:entry, 0, :changes, 0, :field).to_s].constantize
    Channel::Whatsapp.cloud_on_waba(waba_id).each { |channel| service.new(channel, event_value).perform }
  end

  def template_status_from_official_number?(phone_number, waba_id)
    url_channel = Channel::Whatsapp.find_by(phone_number: phone_number)
    return true if url_channel&.provider == 'whatsapp_cloud' && url_channel.provider_config['business_account_id'] == waba_id

    Rails.logger.warn("[whatsapp] template_status_update rejected: WABA id=#{waba_id} on the URL of #{phone_number}")
    false
  end

  def get_channel_from_wb_payload(wb_params)
    phone_number = "+#{wb_params[:entry].first[:changes].first.dig(:value, :metadata, :display_phone_number)}"
    phone_number_id = wb_params[:entry].first[:changes].first.dig(:value, :metadata, :phone_number_id)
    channel = Channel::Whatsapp.find_by(phone_number: phone_number)
    # validate to ensure the phone number id matches the whatsapp channel
    return channel if channel && channel.provider_config['phone_number_id'] == phone_number_id
  end
end

Webhooks::WhatsappEventsJob.prepend_mod_with('Webhooks::WhatsappEventsJob')
