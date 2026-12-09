# Moves every overdue account one step down the delinquency ladder (suspension
# on day Billing::DelinquencyLadder::SUSPENSION_DAYS, then the cleanup of the
# messages kept during the suspension). Runs every morning at 07:00 São Paulo.
class Billing::DelinquencyLadderJob < ApplicationJob
  queue_as :low

  def perform
    Account.billing_overdue.find_each do |account|
      Billing::DelinquencyLadder.new(account).advance!
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end
end
