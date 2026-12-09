# Sends one overdue notice of the delinquency ladder (Billing::OverdueNoticeService).
# Not retried: each recipient's outcome is recorded instead.
class Billing::OverdueNoticeJob < ApplicationJob
  queue_as :default

  def perform(account_id, kind, cycle)
    Billing::OverdueNoticeService.new(account: Account.find(account_id), kind: kind, cycle: cycle).perform
  end
end
