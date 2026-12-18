# The daily look at the older monthly customers (Billing::LegacyMonthlySubscription)
# in Stripe, run by Billing::DelinquencyLadderJob before the ladder moves:
#
#   * an account on their track whose invoice was paid (or voided) without us
#     hearing about it comes back;
#   * with the key on (Super Admin → Settings → Commercial), an account with an
#     overdue invoice enters the ladder, on day 0 today, however old the debt.
#
# It is the only way in: an invoice sent to the customer never fails, it just
# falls due, so there is no event to rely on. `overdue` is also who Financeiro →
# Assinaturas lists as "Em atraso", with the key on or off.
class Billing::LegacyMonthlyOverdueScan
  CONFIG_KEY = 'BILLING_LADDER_LEGACY_MONTHLY_ENABLED'.freeze
  TRACK = Billing::DelinquencyLadder::LEGACY_MONTHLY
  CLOSED_STATUSES = %w[paid void].freeze

  Overdue = Struct.new(:account, :invoice, keyword_init: true)

  # `subscriptions`: every Stripe subscription, when the caller has them.
  pattr_initialize [:client, :subscriptions]

  def self.enabled?
    ActiveModel::Type::Boolean.new.cast(GlobalConfigService.load(CONFIG_KEY, false)) || false
  end

  def perform
    each_safely(Account.where(billing_ladder_track: TRACK)) { |account| bring_back(account) }
    return unless self.class.enabled?

    by_account = overdue.index_by(&:account)
    each_safely(by_account.keys) { |account| enter(by_account[account]) }
  end

  # One per account, with its oldest overdue invoice.
  def overdue
    @overdue ||= live_by_account.filter_map do |account, account_subscriptions|
      invoices = account_subscriptions.flat_map { |subscription| open_invoices.fetch(subscription.id, []) }
                                      .select { |invoice| Billing::OverdueInvoices.overdue?(invoice) }
      Overdue.new(account: account, invoice: invoices.min_by { |invoice| invoice['created'] }) if invoices.any?
    end
  end

  private

  # An account the team suspended is not a customer to warn.
  def enter(entry)
    return if entry.account.suspended?

    Billing::DelinquencyLadder.new(entry.account).start!(invoice: entry.invoice, track: TRACK)
  end

  def bring_back(account)
    charge = account.billing_events.where(event: 'payment_failed').order(:id).last
    invoice = client.retrieve_invoice(charge.metadata['invoice_id'])
    Billing::DelinquencyLadder.new(account).settle!(invoice: invoice) if CLOSED_STATUSES.include?(invoice['status'])
  end

  def live_by_account
    live = Billing::LegacyMonthlySubscription.among(subscriptions || client.list_subscriptions)
                                             .select { |subscription| Billing::LegacyMonthlySubscription.live?(subscription) }
                                             .group_by(&:customer)
    Account.where(stripe_customer_id: live.keys).index_with { |account| live[account.stripe_customer_id] }
  end

  def open_invoices
    @open_invoices ||= client.open_invoices.group_by { |invoice| Billing::SubscriptionAccountResolver.subscription_id(invoice) }
  end

  def each_safely(accounts)
    accounts.each do |account|
      yield account
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
