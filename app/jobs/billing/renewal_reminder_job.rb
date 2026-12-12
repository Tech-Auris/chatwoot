# The daily round of the license renewal (07:00 São Paulo):
#
#   * each open period gets its notices 15, 5 and 1 day before the due date
#     (one per threshold, caught up the next day if a run was missed) while it
#     is not paid;
#   * on the due date, an unpaid period puts the account on the delinquency
#     ladder (AI off on day 0, suspension on day 10), with the renewal page as
#     the way to pay;
#   * a semiannual or annual recurring card only gets a reminder 15 days
#     before Stripe charges it.
class Billing::RenewalReminderJob < ApplicationJob
  queue_as :low

  def perform
    today = LicenseRenewal.today
    LicenseRenewal.open_periods.where(due_on: ..today + LicenseRenewal::ALERT_WINDOW_DAYS).includes(:account).find_each do |renewal|
      remind(renewal, today)
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: renewal.account).capture_exception
    end
    remind_recurring_cards(today)
  end

  private

  def remind(renewal, today)
    days = renewal.days_left(today)
    return start_ladder(renewal) if days <= 0

    threshold = LicenseRenewal::REMINDER_DAYS.min_by { |limit| limit >= days ? limit : Float::INFINITY }
    return if renewal.reminders_sent.key?(threshold.to_s)

    renewal.update!(reminders_sent: renewal.reminders_sent.merge(threshold.to_s => Time.current.iso8601))
    Billing::RenewalNoticeJob.perform_later(renewal.account_id, "renewal_#{threshold}", renewal.due_on.iso8601, renewal.id)
  end

  def start_ladder(renewal)
    return if renewal.reminders_sent.key?('ladder')

    renewal.update!(reminders_sent: renewal.reminders_sent.merge('ladder' => Time.current.iso8601))
    Billing::DelinquencyLadder.new(renewal.account).start!(invoice: { 'id' => "license_renewal_#{renewal.id}",
                                                                      'hosted_invoice_url' => renewal.public_url },
                                                           sales_quote: renewal.sales_quote)
  end

  def remind_recurring_cards(today)
    AccountSubscription.payment_method_card_recurring.where(billing_cycle: %w[semiannual annual]).includes(:account).find_each do |subscription|
      due_on = subscription.renews_on(today - 1.day)
      next unless (due_on - today).to_i.between?(1, LicenseRenewal::ALERT_WINDOW_DAYS)

      Billing::RenewalNoticeJob.perform_later(subscription.account_id, 'renewal_card_recurring', due_on.iso8601)
    end
  end
end
