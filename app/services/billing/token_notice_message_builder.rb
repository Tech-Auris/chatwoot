# The text of a token notice (Billing::TokenNoticeService), for WhatsApp and
# for the e-mail, in the current locale. Same shape as the license notices
# (Billing::OverdueNoticeMessageBuilder), so the mailer and the WhatsApp
# sender take either.
#
# Dates are the customer's (São Paulo) calendar.
class Billing::TokenNoticeMessageBuilder
  SCOPE = 'billing_token_notice'.freeze
  # Days the customer has to register a payment method before the AI is
  # turned off (Billing::TokenPaymentRequirement).
  PAYMENT_MISSING_DAYS = 5

  pattr_initialize [:account!, :kind!, :token_invoice]

  def subject
    t("subject.#{kind}", **values)
  end

  def whatsapp(name)
    greeting = name.present? ? t('greeting', name: first_name(name)) : t('greeting_plain')
    lines = paragraphs(bold: %w[* *], escape: false)
    lines.insert(-2, t(payment_missing? ? 'register_link' : 'pay_link', url: invoice_url)) if paid_link?
    ["#{greeting} #{t('from')}", *lines].join("\n\n")
  end

  # HTML paragraphs; the button is in the template.
  def email_paragraphs(name)
    greeting = name.present? ? t('email_greeting', name: ERB::Util.html_escape(first_name(name))) : t('email_greeting_plain')
    [greeting, *paragraphs(bold: %w[<strong> </strong>], escape: true)]
  end

  def paid_link?
    kind != 'token_paid' && invoice_url.present?
  end

  # Where to pay (the boleto for an account that pays by boleto) or, without
  # a payment method, where to register one.
  def invoice_url
    return subscription_url if payment_missing?

    (account.token_payment_method_boleto? && token_invoice.boleto_url.presence) || token_invoice.hosted_invoice_url
  end

  def pay_button
    t(payment_missing? ? 'register_button' : 'pay_button')
  end

  def self.payment_missing_ai_off_on(account)
    account.token_payment_missing_since && (local_date(account.token_payment_missing_since) + PAYMENT_MISSING_DAYS.days)
  end

  def self.local_date(time)
    time.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date
  end

  private

  def paragraphs(bold:, escape:)
    args = values.transform_values { |value| escape ? ERB::Util.html_escape(value.to_s) : value }.merge(b: bold[0], b_end: bold[1])
    paragraph_keys.map { |key| t(key, **args) }
  end

  def paragraph_keys
    case kind
    when 'token_issued' then ['issued', "issued_#{account.token_payment_method}", 'report_place']
    when 'token_overdue' then %w[overdue overdue_deadline automatic]
    when 'token_ai_disabled' then %w[ai_disabled automatic]
    when 'token_paid' then token_invoice.ai_off_at ? %w[paid paid_ai_back thanks] : %w[paid thanks]
    when 'token_payment_missing' then %w[payment_missing payment_missing_deadline]
    else %w[payment_missing_ai_disabled payment_missing_back]
    end
  end

  def values
    @values ||= { clinic: account.name, today: day_month(today) }.merge(invoice_values, payment_missing_values)
  end

  def invoice_values
    return {} if token_invoice.nil?

    { month: month_label, amount: money(token_invoice.amount), due_on: day_month(token_invoice.due_on),
      pay_until: day_month(token_invoice.ai_off_on - 1.day), ai_off_on: day_month(token_invoice.ai_off_on),
      report: report }
  end

  def payment_missing_values
    ai_off_on = self.class.payment_missing_ai_off_on(account)
    return {} if ai_off_on.nil?

    { register_until: day_month(ai_off_on - 1.day), payment_missing_ai_off_on: day_month(ai_off_on) }
  end

  # "9.820 mensagens de texto (R$ 589,20), 372 áudios (R$ 74,40)"
  def report
    token_invoice.items.map do |item|
      t("categories.#{item['category']}", count: item['quantity'], quantity: number(item['quantity'])) + " (#{money(item['amount'])})"
    end.join(', ')
  end

  def payment_missing?
    Billing::TokenNoticeService::PAYMENT_MISSING_KINDS.include?(kind)
  end

  def subscription_url
    "#{ENV.fetch('FRONTEND_URL', '').chomp('/')}/app/accounts/#{account.id}/settings/subscription"
  end

  def month_label
    year, month = token_invoice.period.split('-').map(&:to_i)
    "#{I18n.t('mailer.billing.price_adjustment.months')[month - 1]}/#{year}"
  end

  def today
    self.class.local_date(Time.current)
  end

  def day_month(date)
    date.strftime('%d/%m')
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents.to_i / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end

  def number(value)
    ActiveSupport::NumberHelper.number_to_delimited(value.to_i, delimiter: '.')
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
