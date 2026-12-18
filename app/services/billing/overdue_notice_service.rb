# Sends one overdue notice of the delinquency ladder (Billing::DelinquencyLadder)
# by e-mail and WhatsApp to everyone who answers for the account
# (Billing::NoticeRecipients):
#
#   failed    — day 0, the charge failed and the AI was turned off
#   warning   — day 0 of an older monthly customer: the AI is turned off in 3 days
#   ai_disabled — day 3 of an older monthly customer: the AI was turned off
#   reminder  — day 5, days left until the suspension
#   last_day  — day 9, suspended tomorrow
#   suspended — day 10, right after the suspension
#   paid      — the payment brought the account back
#
# `cycle` is the `billing_overdue_since` (ISO 8601) of the ladder cycle the
# notice is about. Each kind goes out once per cycle, and a billing notice is
# dropped when the account already left that cycle (paid in the meantime).
#
# WhatsApp goes out only from the billing number (Settings → Commercial →
# "WhatsApp de cobrança"), never from the commercial one: without it the
# messages are recorded as failed and the e-mail still goes. A recipient that
# fails is recorded and not retried; the others go on.
class Billing::OverdueNoticeService
  BILLING_KINDS = %w[failed warning ai_disabled reminder last_day suspended].freeze
  NOT_CONFIGURED = 'WhatsApp de cobrança não configurado'.freeze

  pattr_initialize [:account!, :kind!, :cycle!]

  def self.whatsapp_inbox
    account_id = GlobalConfigService.load('BILLING_WHATSAPP_ACCOUNT_ID', nil)
    inbox_id = GlobalConfigService.load('BILLING_WHATSAPP_INBOX_ID', nil)
    Inbox.find_by(id: inbox_id, account_id: account_id) if account_id.present? && inbox_id.present?
  end

  def perform
    return if stale? || already_sent?

    recipients = Billing::NoticeRecipients.new(account)
    recipients.emails.each { |recipient| deliver_email(recipient) }
    recipients.phones.each { |recipient| deliver_whatsapp(recipient) }
  end

  private

  # The account already left the ladder cycle the notice is about.
  def stale?
    BILLING_KINDS.include?(kind) && account.billing_overdue_since&.iso8601 != cycle
  end

  def already_sent?
    account.billing_events.where(event: ["billing_notice_#{kind}_sent", "billing_notice_#{kind}_failed"])
           .exists?(['metadata->>? = ?', 'cycle', cycle])
  end

  def deliver_email(recipient)
    email(recipient).deliver_now
    record('sent', 'email', mask_email(recipient.address))
  rescue StandardError => e
    record('failed', 'email', mask_email(recipient.address), e.message)
  end

  def deliver_whatsapp(recipient)
    masked = mask_phone(recipient.address)
    return record('failed', 'whatsapp', masked, NOT_CONFIGURED) if whatsapp_inbox.nil?

    content = I18n.with_locale(locale) { message_builder.whatsapp(recipient.name) }
    Whatsapp::OutboundMessenger.new(inbox: whatsapp_inbox, phone: recipient.address, name: recipient.name, content: content).perform
    record('sent', 'whatsapp', masked)
  rescue StandardError => e
    record('failed', 'whatsapp', masked, e.message)
  end

  def email(recipient)
    BillingMailer.with(account: account).overdue_notice(kind, recipient.address, recipient.name)
  end

  def message_builder
    Billing::OverdueNoticeMessageBuilder.new(account: account, kind: kind)
  end

  def whatsapp_inbox
    return @whatsapp_inbox if defined?(@whatsapp_inbox)

    @whatsapp_inbox = self.class.whatsapp_inbox
  end

  def locale
    I18n.available_locales.map(&:to_s).include?(account.locale) ? account.locale : I18n.default_locale
  end

  def record(outcome, channel, recipient, error = nil)
    account.billing_events.create!(event: "billing_notice_#{kind}_#{outcome}",
                                   metadata: { cycle: cycle, channel: channel, recipient: recipient, error: error&.truncate(250) }.compact)
  end

  def mask_email(email)
    local, domain = email.split('@', 2)
    "#{local[0, 2]}***@#{domain}"
  end

  def mask_phone(digits)
    "+#{digits[0, 4]}****#{digits[-4..]}"
  end
end
