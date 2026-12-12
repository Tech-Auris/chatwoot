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
  # or of the postpaid tokens (Billing::TokenNoticeService, the `token_*`
  # kinds) to one recipient, greeted by name.
  def overdue_notice(kind, email, name, token_invoice_id = nil)
    return unless smtp_config_set_or_development?

    @notice = notice_builder(kind, token_invoice_id)
    @notice_name = name
    send_mail_with_liquid(to: email, subject: @notice.subject)
  end

  # One license renewal notice (Billing::RenewalNoticeService) to one recipient.
  def renewal_notice(kind, email, name, due_on, renewal_id = nil)
    return unless smtp_config_set_or_development?

    @renewal_notice = Billing::RenewalNoticeMessageBuilder.new(account: Current.account, kind: kind, due_on: Date.parse(due_on),
                                                              renewal: LicenseRenewal.find_by(id: renewal_id))
    @notice_name = name
    send_mail_with_liquid(to: email, subject: @renewal_notice.subject)
  end

  private

  def liquid_locals
    return super.merge(renewal_notice_locals) if @renewal_notice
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
      pay_button: @notice.pay_button
    }
  end

  def renewal_notice_locals
    {
      paragraphs: @renewal_notice.email_paragraphs(@notice_name),
      renewal_url: (@renewal_notice.renewal_url if @renewal_notice.renew_link?),
      renew_button: @renewal_notice.renew_button
    }
  end

  def notice_builder(kind, token_invoice_id)
    return Billing::OverdueNoticeMessageBuilder.new(account: Current.account, kind: kind) unless kind.start_with?('token_')

    Billing::TokenNoticeMessageBuilder.new(account: Current.account, kind: kind, token_invoice: TokenInvoice.find_by(id: token_invoice_id))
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
    Billing::RenewalNoticeMessageBuilder.consultant_url
  end
end
