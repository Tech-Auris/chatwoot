# Sends a single `ConversionEventDispatch` to Meta's Conversions API.
# Called from `MarketingConversionDispatchJob` (Sidekiq exponential backoff),
# so transient failures re-raise for the job to retry; permanent failures
# (invalid access token, missing pixel, etc.) mark the dispatch
# `permanently_failed` and swallow the error.
#
# Payload contract for click-to-messaging conversions (per Meta CAPI docs):
#   * action_source: "business_messaging"
#   * messaging_channel: "whatsapp" | "instagram" | "messenger"
#   * user_data.ctwa_clid — the click token we captured on the first inbound
#     (Cloud + Baileys), the same field that lets Meta close the loop back
#     to the ad. Falls back to nil for organic contacts.
#   * user_data.em / ph — SHA256 of lowercased-trimmed email / normalized
#     phone. Only ever in memory; never persisted in the raw form.
#   * user_data.whatsapp_business_account_id (WhatsApp) or page_id
#     (Messenger) — the account Meta ties the event to.
#   * event_name — only the names Meta accepts for business messaging
#     (ConversionEvent::META_EVENT_NAMES); `Lead` or `Schedule` are rejected.
#
# Leads that came through a website form (campaign_referral with an `fbclid`
# and no `ctwa_clid`, recorded by n8n) are not messaging conversions for Meta:
# they go as `action_source: "system_generated"` (an event the business logs
# after the fact, like a CRM stage change) with `user_data.fbc` built from the
# fbclid, which is what ties the event back to the ad click.
#
# Idempotency: Meta dedupes by `event_id` within a 7-day window, so a Sidekiq
# retry of the same dispatch (identical event_id) is safe on their side too.
class Marketing::MetaCapiDispatcher
  META_API_VERSION = 'v20.0'.freeze

  # Error subcodes Meta returns that are NOT worth retrying — token is
  # invalid, pixel doesn't exist, request malformed. Everything else
  # (rate limits, 5xx, network) re-raises for Sidekiq's exponential
  # backoff to catch. See https://developers.facebook.com/docs/marketing-api/error-reference
  PERMANENT_ERROR_CODES = [100, 190, 803, 2500].freeze

  MESSAGING_CHANNEL_BY_TYPE = {
    'Channel::Whatsapp' => 'whatsapp',
    'Channel::Instagram' => 'instagram',
    'Channel::FacebookPage' => 'messenger'
  }.freeze

  pattr_initialize [:dispatch!]

  def perform
    return if dispatch.sent?

    pixel = dispatch.marketing_pixel
    return mark_permanently_failed!(reason: 'no active meta pixel') unless pixel&.test_mode? || pixel&.active?

    reason = unsendable_reason
    return mark_permanently_failed!(reason: reason) if reason

    payload = build_payload(pixel)
    dispatch.update!(payload: payload, attempts: dispatch.attempts + 1, last_attempted_at: Time.current)

    response = post_to_meta(pixel, payload)
    handle_response(response)
  end

  private

  # `data` is an array so we could batch someday. For now we always send
  # exactly one event per dispatch — retries stay simple. test_event_code
  # makes the event land in Events Manager → Test Events instead of the real
  # feed, while the pixel is in `test_mode`.
  def build_payload(pixel)
    body = { data: [event_hash], partner_agent: 'aurischat-capi/1.0' }
    body[:test_event_code] = pixel.test_event_code if pixel.send_as_test?
    body
  end

  def event_hash
    event = {
      event_name: dispatch.conversion_event.meta_event_name,
      event_time: dispatch.created_at.to_i,
      event_id: dispatch.event_id,
      user_data: user_data
    }
    value_cents = dispatch.value_cents
    event[:custom_data] = { value: value_cents / 100.0, currency: 'BRL' } if value_cents
    return event.merge(action_source: 'system_generated') if form_lead?

    event.merge(action_source: 'business_messaging', messaging_channel: messaging_channel)
  end

  def referral
    @referral ||= begin
      attributes = dispatch.conversation.additional_attributes
      (attributes.is_a?(Hash) && attributes['campaign_referral']) || {}
    end
  end

  def form_lead?
    referral['fbclid'].present? && referral['ctwa_clid'].blank?
  end

  # Meta's click id cookie format: fb.<subdomain index>.<creation ms>.<fbclid>.
  # Creation time is when the click was captured — the form submission, or the
  # conversation's creation when n8n did not send it.
  def fbc
    return if referral['fbclid'].blank?

    captured_at = referral['captured_at'].to_i.positive? ? Time.zone.at(referral['captured_at'].to_i) : dispatch.conversation.created_at
    "fb.1.#{(captured_at.to_f * 1000).to_i}.#{referral['fbclid']}"
  end

  def messaging_channel
    MESSAGING_CHANNEL_BY_TYPE[channel.class.name]
  end

  def channel
    dispatch.conversation.inbox.channel
  end

  # Messaging events Meta is certain to reject, so they are not sent at all.
  # WhatsApp needs the number's WhatsApp Business Account — which a Baileys
  # (WhatsApp Web) number does not have — plus either the ctwa_clid or the
  # page_id, and we only ever have the former.
  def unsendable_reason
    return if form_lead?
    return 'inbox channel not supported by business messaging' if messaging_channel.nil?
    return if messaging_channel != 'whatsapp'
    return 'whatsapp number without a WhatsApp Business Account' if whatsapp_business_account_id.blank?

    'whatsapp conversation without ctwa_clid' if referral['ctwa_clid'].blank?
  end

  def whatsapp_business_account_id
    channel.provider_config['business_account_id'] if channel.provider == 'whatsapp_cloud'
  end

  def user_data
    contact = dispatch.conversation.contact

    {
      em: hashed_emails(contact),
      ph: hashed_phones(contact),
      ctwa_clid: referral['ctwa_clid'],
      fbc: fbc
    }.merge(messaging_ids).compact
  end

  # The account Meta ties a messaging event to: the WhatsApp Business Account
  # or the Facebook page. Form leads are not messaging events and skip it.
  def messaging_ids
    return {} if form_lead?
    return { whatsapp_business_account_id: whatsapp_business_account_id } if messaging_channel == 'whatsapp'
    return { page_id: channel.page_id } if messaging_channel == 'messenger'

    {}
  end

  def hashed_emails(contact)
    return nil if contact.email.blank?

    [sha256(contact.email.downcase.strip)]
  end

  # Meta expects phone digits only (no +, no formatting). Contact numbers are
  # stored E.164 with a leading +; strip everything except digits.
  def hashed_phones(contact)
    return nil if contact.phone_number.blank?

    digits = contact.phone_number.gsub(/\D/, '')
    return nil if digits.blank?

    [sha256(digits)]
  end

  def sha256(value)
    Digest::SHA256.hexdigest(value)
  end

  def post_to_meta(pixel, payload)
    HTTParty.post(
      "https://graph.facebook.com/#{META_API_VERSION}/#{pixel.pixel_id}/events",
      body: payload.merge(access_token: pixel.access_token).to_json,
      headers: { 'Content-Type' => 'application/json' },
      timeout: 10
    )
  end

  def handle_response(response)
    parsed = safe_parse(response)
    dispatch.update!(response: parsed)

    return dispatch.update!(status: :sent) if response.success?
    return mark_permanently_failed!(reason: parsed) if permanent_error?(parsed)

    dispatch.update!(status: :failed)
    raise "Meta CAPI transient error (HTTP #{response.code}): #{parsed.inspect}"
  end

  def safe_parse(response)
    return { 'raw_body' => response.body.to_s } if response.parsed_response.nil?

    response.parsed_response.is_a?(Hash) ? response.parsed_response : { 'raw_body' => response.body.to_s }
  end

  def permanent_error?(parsed)
    return false unless parsed.is_a?(Hash)

    code = parsed.dig('error', 'code').to_i
    PERMANENT_ERROR_CODES.include?(code)
  end

  def mark_permanently_failed!(reason:)
    payload = { permanently_failed_reason: reason }
    dispatch.update!(status: :permanently_failed, response: dispatch.response.merge(payload))
  end
end
