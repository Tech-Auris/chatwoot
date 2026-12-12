# The text of a license renewal notice (Billing::RenewalNoticeService), for
# WhatsApp and for the e-mail, in the current locale:
#
#   renewal_15, renewal_5, renewal_1 — the license renews on the due date: the
#     amount, the link to the renewal page and "Fale com o consultor" (never how
#     to cancel);
#   renewal_card_recurring — the recurring card will be charged on its own;
#   renewal_paid — the renewal was confirmed.
class Billing::RenewalNoticeMessageBuilder
  SCOPE = 'billing_renewal_notice'.freeze
  PARAGRAPHS = {
    'renewal_15' => %w[due amount consultant],
    'renewal_5' => %w[due amount consultant],
    'renewal_1' => %w[due_tomorrow amount consultant],
    'renewal_card_recurring' => %w[card_recurring card_recurring_nothing],
    'renewal_paid' => %w[paid paid_next thanks]
  }.freeze

  # `renewal`: the period the notice is about (none for the recurring card,
  # which renews in Stripe on `due_on`).
  def initialize(account:, kind:, due_on:, renewal: nil)
    @account = account
    @kind = kind
    @due_on = due_on
    @renewal = renewal
  end

  # The commercial WhatsApp number (Settings → Commercial), the one the
  # consultant answers on.
  def self.consultant_url
    number = Inbox.find_by(id: Sales::LeadWhatsappMessenger.inbox_id)&.channel.try(:phone_number).to_s.delete('^0-9')
    number.present? ? "https://wa.me/#{number}" : ENV.fetch('FRONTEND_URL', '')
  end

  def subject
    I18n.t("#{SCOPE}.subject.#{kind}", **values)
  end

  def whatsapp(name)
    greeting = name.present? ? t('greeting', name: first_name(name)) : t('greeting_plain')
    lines = paragraphs(bold: %w[* *], escape: false)
    lines.insert(-2, t('renew_link', url: renewal_url)) if renew_link?
    ["#{greeting} #{t('from')}", *lines].join("\n\n")
  end

  def email_paragraphs(name)
    greeting = name.present? ? t('email_greeting', name: ERB::Util.html_escape(first_name(name))) : t('email_greeting_plain')
    [greeting, *paragraphs(bold: %w[<strong> </strong>], escape: true)]
  end

  def renew_link?
    %w[renewal_15 renewal_5 renewal_1].include?(kind) && renewal.present?
  end

  def renewal_url
    renewal&.public_url
  end

  def renew_button
    t('renew_button')
  end

  private

  attr_reader :account, :kind, :due_on, :renewal

  def paragraphs(bold:, escape:)
    args = values.transform_values { |value| escape ? ERB::Util.html_escape(value.to_s) : value }.merge(b: bold[0], b_end: bold[1])
    PARAGRAPHS.fetch(kind).map { |key| t(key, **args) }
  end

  def values
    @values ||= {
      clinic: account.name,
      due_on: due_on.strftime('%d/%m/%Y'),
      days: (due_on - LicenseRenewal.today).to_i,
      next_due_on: next_due_on&.strftime('%d/%m/%Y'),
      consultant_url: self.class.consultant_url
    }.merge(amounts)
  end

  def amounts
    return {} unless renewal && kind != 'renewal_paid' && kind != 'renewal_card_recurring'

    pricing = Billing::RenewalPricing.new(renewal)
    { amount: money(pricing.total), pix_amount: money(pricing.pix_amount), pix_percent: pricing.pix_discount_percent,
      installments: pricing.installments, installment_amount: money(pricing.installment_amount) }
  end

  def next_due_on
    return unless kind == 'renewal_paid'

    LicenseRenewal.current_for(account)&.due_on
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end

  def first_name(name)
    parts = name.to_s.split
    parts.first.end_with?('.') ? parts.first(2).join(' ') : parts.first
  end

  def t(key, **)
    I18n.t("#{SCOPE}.#{key}", **)
  end
end
