# Moves every overdue account one step down the delinquency ladder (suspension
# on day Billing::DelinquencyLadder::SUSPENSION_DAYS, then the cleanup of the
# messages kept during the suspension), after looking for the older monthly
# customers who fell behind or paid (Billing::LegacyMonthlyOverdueScan). Runs every morning at 07:00 São Paulo.
class Billing::DelinquencyLadderJob < ApplicationJob
  queue_as :low

  def perform
    scan_legacy_monthly
    Account.billing_overdue.find_each do |account|
      Billing::DelinquencyLadder.new(account).advance!
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end

  private

  # Stripe being down must not hold back who is already on the ladder.
  def scan_legacy_monthly
    Billing::LegacyMonthlyOverdueScan.new.perform
  rescue StandardError => e
    ChatwootExceptionTracker.new(e).capture_exception
  end
end
