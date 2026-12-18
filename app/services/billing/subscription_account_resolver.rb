# The one place that answers "whose account is this Stripe invoice?" for the
# delinquency ladder. The answer comes from the proposal that sold the
# subscription: by the subscription id kept on it, or by the `sales_quote_id`
# the checkout stamped on the subscription (monthly sales made before the id
# was kept). An older monthly customer has no proposal and is found by the
# Stripe customer, only while on that track of the ladder (entered through
# Billing::LegacyMonthlyOverdueScan), so no other account changes path.
#
# Returns `{ account:, sales_quote: }`, or nil for an invoice no account owns
# (the token batches, a subscription sold elsewhere).
#
# The invoice is a `Stripe::StripeObject`: it supports `[]` but not `dig`.
class Billing::SubscriptionAccountResolver
  def self.call(invoice)
    new(invoice).call
  end

  # Moved under `parent.subscription_details` in the 2025-03-31 API; older
  # endpoint versions still send it at the top level.
  def self.subscription_details(invoice)
    parent = invoice['parent']
    (parent && parent['subscription_details']) || invoice['subscription_details']
  end

  def self.subscription_id(invoice)
    invoice['subscription'].presence || subscription_details(invoice)&.[]('subscription')
  end

  def initialize(invoice)
    @invoice = invoice
  end

  def call
    return if token_batch?

    quote = quote_by_subscription || quote_by_metadata
    return { account: quote.account, sales_quote: quote } if quote&.account

    account = legacy_monthly_account if quote.nil?
    { account: account, sales_quote: nil } if account
  end

  private

  def token_batch?
    metadata = @invoice['metadata']
    metadata.present? && metadata[Integrations::Stripe::Client::BILLING_SOURCE_METADATA_KEY] == 'token_batch'
  end

  def quote_by_subscription
    SalesQuote.find_by(stripe_subscription_id: subscription_id) if subscription_id.present?
  end

  def quote_by_metadata
    metadata = subscription_details && subscription_details['metadata']
    SalesQuote.find_by(id: metadata['sales_quote_id']) if metadata.present? && metadata['sales_quote_id'].present?
  end

  def legacy_monthly_account
    return if @invoice['customer'].blank?

    Account.find_by(stripe_customer_id: @invoice['customer'], billing_ladder_track: Billing::DelinquencyLadder::LEGACY_MONTHLY)
  end

  def subscription_details
    self.class.subscription_details(@invoice)
  end

  def subscription_id
    self.class.subscription_id(@invoice)
  end
end
