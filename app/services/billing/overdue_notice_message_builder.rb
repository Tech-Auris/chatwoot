# The text of an overdue notice (Billing::OverdueNoticeService), for WhatsApp
# and for the e-mail, in the current locale. The billing notices (`failed`,
# `reminder`, `last_day`, `suspended`) say the charge failed, that the AI is
# off and the front desk must follow the chat by hand, when the access is
# suspended and how to pay; `paid` says everything is back.
#
# Dates are the customer's (São Paulo) calendar, as in the delinquency ladder.
class Billing::OverdueNoticeMessageBuilder
  SCOPE = 'billing_overdue_notice'.freeze
  PARAGRAPHS = {
    'failed' => %w[status_failed deadline_days automatic],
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
    ["#{greeting} #{t('from')}", *lines].join("\n\n")
  end

  # HTML paragraphs; the "Regularizar pagamento" button is in the template.
  def email_paragraphs(name)
    greeting = name.present? ? t('email_greeting', name: ERB::Util.html_escape(first_name(name))) : t('email_greeting_plain')
    [greeting, *paragraphs(bold: %w[<strong> </strong>], escape: true)]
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
    }
  end

  def suspension_on
    @suspension_on ||= Billing::DelinquencyLadder.new(account).suspension_on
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
