# Sends one notice of the postpaid tokens (Billing::TokenNoticeService).
# Not retried: each recipient's outcome is recorded instead.
class Billing::TokenNoticeJob < ApplicationJob
  queue_as :default

  def perform(account_id, kind, cycle, token_invoice_id = nil)
    Billing::TokenNoticeService.new(account: Account.find(account_id), kind: kind, cycle: cycle,
                                    token_invoice: token_invoice_id && TokenInvoice.find(token_invoice_id)).perform
  end
end
