# Sends `clinic_context.updated` to the n8n flow that rewrites the secretary's cache of one clinic
# (Super Admin → Settings → Secretary: CLINIC_CONTEXT_WEBHOOK_URL). Signed like the secretary
# webhook (Webhooks::Trigger: X-Chatwoot-Timestamp + X-Chatwoot-Signature, sha256 HMAC of
# "timestamp.body") with CLINIC_CONTEXT_WEBHOOK_SECRET. The flow then reads GET clinic_context.
# Nothing goes out without a URL or for an account still on the Dashboard.
class Clinic::ContextUpdatedJob < ApplicationJob
  queue_as :default

  EVENT = 'clinic_context.updated'.freeze
  URL_CONFIG = 'CLINIC_CONTEXT_WEBHOOK_URL'.freeze
  SECRET_CONFIG = 'CLINIC_CONTEXT_WEBHOOK_SECRET'.freeze

  def perform(account_id)
    url = GlobalConfigService.load(URL_CONFIG, '').to_s.strip
    account = Account.find_by(id: account_id)
    return if url.blank? || !account&.internal_onboarding_migrated?

    payload = { event: EVENT, account: { id: account.id, guid: account.guid, name: account.name }, changed_at: Time.current.iso8601 }
    WebhookJob.perform_later(url, payload, :account_webhook, secret: GlobalConfigService.load(SECRET_CONFIG, '').to_s.presence,
                                                             delivery_id: SecureRandom.uuid)
  end
end
