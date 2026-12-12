# Every morning (07:00 São Paulo): moves each open token invoice one step
# (Billing::TokenInvoiceLadder: card charge on the due date, warning the day
# after, AI off on day 11) and checks who has the AI on with no way to pay
# the tokens (Billing::TokenPaymentRequirement).
class Billing::TokenLadderJob < ApplicationJob
  queue_as :low

  def perform
    TokenInvoice.status_open.includes(:account).find_each do |token_invoice|
      Billing::TokenInvoiceLadder.new(token_invoice).advance!
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: token_invoice.account).capture_exception
    end

    Billing::TokenPaymentRequirement.new.perform
  end
end
