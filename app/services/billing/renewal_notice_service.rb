# Sends one license renewal notice (Billing::RenewalNoticeMessageBuilder) by
# e-mail and WhatsApp to everyone who answers for the account
# (Billing::NoticeRecipients: who signed up and the billing contact). The
# confirmation of the payment (`renewal_paid`) goes by e-mail only.
#
# WhatsApp goes out from the billing number only, like the overdue notices
# (Billing::OverdueNoticeService.whatsapp_inbox). Each kind goes out once per
# due date; a recipient that fails is recorded and the others go on.
class Billing::RenewalNoticeService
  NOT_CONFIGURED = Billing::OverdueNoticeService::NOT_CONFIGURED

  def initialize(account:, kind:, due_on:, renewal: nil)
    @account = account
    @kind = kind
    @due_on = due_on
    @renewal = renewal
  end

  def perform
    return if already_sent?

    recipients = Billing::NoticeRecipients.new(account)
    recipients.emails.each { |recipient| deliver_email(recipient) }
    recipients.phones.each { |recipient| deliver_whatsapp(recipient) } unless kind == 'renewal_paid'
  end

  private

  attr_reader :account, :kind, :due_on, :renewal

  def already_sent?
    account.billing_events.where(event: ["billing_notice_#{kind}_sent", "billing_notice_#{kind}_failed"])
           .exists?(['metadata->>? = ?', 'due_on', due_on.iso8601])
  end

  def deliver_email(recipient)
    BillingMailer.with(account: account).renewal_notice(kind, recipient.address, recipient.name, due_on.iso8601, renewal&.id).deliver_now
    record('sent', 'email', mask_email(recipient.address))
  rescue StandardError => e
    record('failed', 'email', mask_email(recipient.address), e.message)
  end

  def deliver_whatsapp(recipient)
    masked = mask_phone(recipient.address)
    inbox = Billing::OverdueNoticeService.whatsapp_inbox
    return record('failed', 'whatsapp', masked, NOT_CONFIGURED) if inbox.nil?

    content = I18n.with_locale(locale) { message_builder.whatsapp(recipient.name) }
    Whatsapp::OutboundMessenger.new(inbox: inbox, phone: recipient.address, name: recipient.name, content: content).perform
    record('sent', 'whatsapp', masked)
  rescue StandardError => e
    record('failed', 'whatsapp', masked, e.message)
  end

  def message_builder
    @message_builder ||= Billing::RenewalNoticeMessageBuilder.new(account: account, kind: kind, due_on: due_on, renewal: renewal)
  end

  def locale
    I18n.available_locales.map(&:to_s).include?(account.locale) ? account.locale : I18n.default_locale
  end

  def record(outcome, channel, recipient, error = nil)
    account.billing_events.create!(event: "billing_notice_#{kind}_#{outcome}",
                                   metadata: { due_on: due_on.iso8601, channel: channel, recipient: recipient,
                                               license_renewal_id: renewal&.id, error: error&.truncate(250) }.compact)
  end

  def mask_email(email)
    local, domain = email.split('@', 2)
    "#{local[0, 2]}***@#{domain}"
  end

  def mask_phone(digits)
    "+#{digits[0, 4]}****#{digits[-4..]}"
  end
end
