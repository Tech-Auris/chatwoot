# E-mails about the customer's Auris subscription, sent to the people who answer
# for the account (Billing::Recipients, Billing::NoticeRecipients).
class BillingMailer < ApplicationMailer
  include FrontendUrlsHelper

  # Tells a customer their monthly plan goes up, with their own amounts —
  # discount included — and the month of the first invoice at the new price.
  def price_adjustment(item, recipients)
    return unless smtp_config_set_or_development?

    @item = item
    send_mail_with_liquid(to: recipients, subject: I18n.t('mailer.billing.price_adjustment.subject'))
  end

  # One overdue notice of the delinquency ladder (Billing::OverdueNoticeService)
  # to one recipient, greeted by name.
  def overdue_notice(kind, email, name)
    return unless smtp_config_set_or_development?

    @notice = Billing::OverdueNoticeMessageBuilder.new(account: Current.account, kind: kind)
    @notice_name = name
    send_mail_with_liquid(to: email, subject: @notice.subject)
  end

  private

  def liquid_locals
    return super.merge(overdue_notice_locals) if @notice

    super.merge(
      month: month_label(@item.first_invoice_on || @item.price_adjustment.effective_on),
      old_amount: money(@item.old_total),
      new_amount: money(@item.new_total),
      consultant_url: consultant_url,
      # Settings → Minha assinatura.
      subscription_url: frontend_url("accounts/#{@item.account_id}/settings/subscription")
    )
  end

  def overdue_notice_locals
    {
      paragraphs: @notice.email_paragraphs(@notice_name),
      invoice_url: (@notice.invoice_url if @notice.paid_link?),
      pay_button: I18n.t('billing_overdue_notice.pay_button')
    }
  end

  def month_label(date)
    I18n.t('mailer.billing.price_adjustment.month', month: I18n.t('mailer.billing.price_adjustment.months')[date.month - 1], year: date.year)
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end

  # The commercial WhatsApp number (Settings → Commercial), the same one the
  # reservation messages go out from.
  def consultant_url
    number = Inbox.find_by(id: Sales::LeadWhatsappMessenger.inbox_id)&.channel.try(:phone_number).to_s.delete('^0-9')
    number.present? ? "https://wa.me/#{number}" : ENV.fetch('FRONTEND_URL', '')
  end
end
