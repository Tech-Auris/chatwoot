# Who receives the overdue notices of an account (Billing::OverdueNoticeService):
#
# - WhatsApp: the person who signed up (phone of the ClickUp deal, the
#   proposal's copy as the fallback) and the billing contact of the account;
# - e-mail: the proposal's e-mail, the account's customers (Billing::Recipients)
#   and the billing contact.
#
# A number or address listed twice gets one message. An account without a
# proposal (older customers) is reached through its users and billing contact.
class Billing::NoticeRecipients
  Recipient = Struct.new(:address, :name, keyword_init: true)

  pattr_initialize :account

  def phones
    seen = []
    [[responsible_phone, quote&.prospect_name], [account.billing_contact_phone, account.billing_contact_name]].filter_map do |phone, name|
      digits = Whatsapp::OutboundMessenger.normalize(phone)
      variants = digits && Whatsapp::OutboundMessenger.variants(digits)
      next if variants.nil? || variants.intersect?(seen)

      seen.concat(variants)
      Recipient.new(address: digits, name: name)
    end
  end

  def emails
    email_candidates.filter_map { |email, name| [email.to_s.strip.downcase, name] if email.present? }
                    .uniq(&:first)
                    .map { |email, name| Recipient.new(address: email, name: name) }
  end

  private

  def email_candidates
    proposal = quote ? [[quote.prospect_email, quote.prospect_name]] : []
    proposal + [[account.email_contact, account.name_owner]] +
      Billing::Recipients.customer_users(account).map { |user| [user.email, user.name] } +
      [[account.billing_contact_email, account.billing_contact_name]]
  end

  def quote
    return @quote if defined?(@quote)

    @quote = SalesQuote.where(account_id: account.id).order(:created_at).last
  end

  def responsible_phone
    return if quote.nil?

    clickup_phone.presence || quote.prospect_phone
  end

  def clickup_phone
    Sales::ClickupProspectSearchService.new.find(quote.clickup_task_id)&.dig(:phone)
  rescue StandardError => e
    Rails.logger.warn("[Billing::NoticeRecipients] ClickUp phone lookup failed for quote #{quote.id}: #{e.message}")
    nil
  end
end
