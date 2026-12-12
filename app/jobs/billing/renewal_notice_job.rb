# Sends one license renewal notice (Billing::RenewalNoticeService). Not
# retried: each recipient's outcome is recorded instead.
class Billing::RenewalNoticeJob < ApplicationJob
  queue_as :default

  def perform(account_id, kind, due_on, renewal_id = nil)
    Billing::RenewalNoticeService.new(account: Account.find(account_id), kind: kind, due_on: Date.parse(due_on),
                                      renewal: LicenseRenewal.find_by(id: renewal_id)).perform
  end
end
