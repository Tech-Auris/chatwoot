# The notices of the postpaid tokens, by e-mail and WhatsApp (billing number),
# to the same people as the license notices (Billing::OverdueNoticeService):
#
#   token_issued      — day 1, the invoice with its usage report and due date
#   token_overdue     — day 6, not paid: the AI is turned off on day 11
#   token_ai_disabled — day 11, the AI was turned off
#   token_paid        — paid after the warning: the AI is back
#   token_payment_missing             — the AI is on with no payment method
#   token_payment_missing_ai_disabled — 5 days later, the AI was turned off
#
# `cycle` keeps each one to a single send: `token_invoice:<id>` for an
# invoice, the `token_payment_missing_since` (ISO 8601) for the payment
# method. A notice that is no longer true when it runs is dropped.
class Billing::TokenNoticeService < Billing::OverdueNoticeService
  PAYMENT_MISSING_KINDS = %w[token_payment_missing token_payment_missing_ai_disabled].freeze

  pattr_initialize [:account!, :kind!, :cycle!, :token_invoice]

  def self.invoice_cycle(token_invoice)
    "token_invoice:#{token_invoice.id}"
  end

  private

  def stale?
    if PAYMENT_MISSING_KINDS.include?(kind)
      account.token_payment_missing_since&.iso8601 != cycle
    else
      kind != 'token_paid' && !token_invoice.reload.status_open?
    end
  end

  def email(recipient)
    BillingMailer.with(account: account).overdue_notice(kind, recipient.address, recipient.name, token_invoice&.id)
  end

  def message_builder
    Billing::TokenNoticeMessageBuilder.new(account: account, kind: kind, token_invoice: token_invoice)
  end
end
