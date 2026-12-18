# Which open Stripe invoices are late, for the delinquency ladder
# (Billing::DelinquencyLadder) and the daily scan that feeds it.
class Billing::OverdueInvoices
  pattr_initialize :account

  # A card invoice has no due date: it is overdue once a charge was tried.
  def self.overdue?(invoice)
    invoice['due_date'].present? ? Time.zone.at(invoice['due_date']).past? : invoice['attempted'] == true
  end

  # Whether the customer still owes something besides the invoice just paid.
  def left_after?(paid_invoice)
    open_invoices(paid_invoice).any? { |invoice| invoice['id'] != paid_invoice['id'] && self.class.overdue?(invoice) }
  end

  private

  # On the track of the older monthly customers only the monthly subscription
  # counts: a one-off or a token invoice does not hold the account back.
  def open_invoices(paid_invoice)
    return monthly_invoices if account.billing_ladder_track == Billing::DelinquencyLadder::LEGACY_MONTHLY
    return [] if paid_invoice['customer'].blank?

    client.list_invoices(status: 'open', customer_id: paid_invoice['customer'], limit: 100).data
  end

  def monthly_invoices
    Billing::LegacyMonthlySubscription.for_account(account, client: client)
                                      .flat_map { |subscription| client.open_invoices(subscription_id: subscription.id) }
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
