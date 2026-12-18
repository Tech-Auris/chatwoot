# A renewal paid on another cycle (a commercial offer) moves the customer to
# that cycle on its due date, not on the payment: from that day on the
# subscription renews, prices its upgrades and charges on the new cycle.
class Billing::ApplyRenewalCyclesJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    LicenseRenewal.status_paid.where.not(billing_cycle: nil).where(due_on: ..LicenseRenewal.today).order(:due_on).find_each do |renewal|
      subscription = renewal.account.account_subscription
      next if subscription.nil? || subscription.cycle_started_on >= renewal.due_on

      previous = subscription.billing_cycle
      subscription.update!(billing_cycle: renewal[:billing_cycle], cycle_started_on: renewal.due_on)
      renewal.account.billing_events.create!(event: 'renewal_cycle_changed',
                                             metadata: { license_renewal_id: renewal.id, from: previous, to: renewal[:billing_cycle] })
    end
  end
end
