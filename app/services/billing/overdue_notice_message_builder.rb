# The text of an overdue notice (Billing::OverdueNoticeService), for WhatsApp
# and for the e-mail, in the current locale. The billing notices (`failed`,
# `reminder`, `last_day`, `suspended`) say the charge failed, that the AI is
# off and the front desk must follow the chat by hand, when the access is
# suspended and how to pay; `paid` says everything is back. The older monthly
# customers get two of their own (`warning`, with the AI still on, and
# `ai_disabled`) and, when they pay by invoice, the link to register a card
# (Billing::LegacySubscriptionCard).
#
# Dates are the customer's (São Paulo) calendar, as in the delinquency ladder.
class Billing::OverdueNoticeMessageBuilder
  SCOPE = 'billing_overdue_notice'.freeze
  PARAGRAPHS = {
    'failed' => %w[status_failed deadline_days automatic],
    'warning' => %w[status_warning warning_deadline warning_automatic],
    'ai_disabled' => %w[status_ai_disabled deadline_days automatic],
    'reminder' => %w[status_overdue deadline_days automatic],
    'last_day' => %w[status_overdue deadline_tomorrow automatic],
    'suspended' => %w[status_suspended automatic],
    'paid' => %w[status_paid paid_back thanks]
  }.freeze

  pattr_initialize [:account!, :kind!]

  def subject
    I18n.t("#{SCOPE}.subject.#{kind}", **values)
  end

  def whatsapp(name)
    greeting = name.present? ? t('greeting', name: first_name(name)) : t('greeting_plain')
    lines = paragraphs(bold: %w[* *], escape: false)
    lines.insert(-2, t('pay_link', url: invoice_url)) if paid_link?
    lines.insert(-2, t('card', link: card_url, b: '*', b_end: '*')) if card_url
    ["#{greeting} #{t('from')}", *lines].join("\n\n")
  end

  # HTML paragraphs; the "Regularizar pagamento" button is in the template.
  def email_paragraphs(name)
    greeting = name.present? ? t('email_greeting', name: ERB::Util.html_escape(first_name(name))) : t('email_greeting_plain')
    lines = paragraphs(bold: %w[<strong> </strong>], escape: true)
    lines.insert(-2, t('card', link: %(<a href="#{card_url}">#{t('card_link')}</a>), b: '<strong>', b_end: '</strong>')) if card_url
    [greeting, *lines]
  end

  def paid_link?
    kind != 'paid' && invoice_url.present?
  end

  def invoice_url
    account.billing_invoice_url
  end

  def pay_button
    t('pay_button')
  end

  private

  def card_url
    return @card_url if defined?(@card_url)

    card = Billing::LegacySubscriptionCard.new(account: account)
    @card_url = (card.url if kind != 'paid' && card.offered?)
  end

  def paragraphs(bold:, escape:)
    args = values.transform_values { |value| escape ? ERB::Util.html_escape(value.to_s) : value }.merge(b: bold[0], b_end: bold[1])
    PARAGRAPHS.fetch(kind).map { |key| t(key, **args) }
  end

  def values
    @values ||= {
      clinic: account.name,
      failed_on: account.billing_overdue_since && day_month(local_date(account.billing_overdue_since)),
      suspension_on: suspension_on && day_month(suspension_on),
      days: suspension_on && (suspension_on - today).to_i,
      days_total: Billing::DelinquencyLadder::SUSPENSION_DAYS,
      paid_on: day_month(today)
    }.merge(legacy_monthly_values)
  end

  def legacy_monthly_values
    ai_off_on = ladder.ai_off_on
    return {} if ai_off_on.nil?

    { amount: money(overdue_amount), ai_off_on: day_month(ai_off_on), ai_off_days: (ai_off_on - today).to_i }
  end

  def suspension_on
    ladder.suspension_on
  end

  def ladder
    @ladder ||= Billing::DelinquencyLadder.new(account)
  end

  def overdue_amount
    account.billing_events.where(event: 'payment_failed').order(:id).last&.metadata&.[]('amount')
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents.to_i / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end

  def today
    local_date(Time.current)
  end

  def local_date(time)
    time.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date
  end

  def day_month(date)
    date.strftime('%d/%m')
  end

  # "Fernanda Alves" → "Fernanda"; a title stays with the name ("Dra. Fernanda").
  def first_name(name)
    parts = name.to_s.split
    parts.first.end_with?('.') ? parts.first(2).join(' ') : parts.first
  end

  def t(key, **)
    I18n.t("#{SCOPE}.#{key}", **)
  end
end
