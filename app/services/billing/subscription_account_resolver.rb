# The one place that answers "whose account is this Stripe invoice?" for the
# delinquency ladder. Today the answer comes from the proposal that sold the
# subscription: by the subscription id kept on it, or by the `sales_quote_id`
# the checkout stamped on the subscription (monthly sales made before the id
# was kept). Customers billed without a proposal get their own lookup here.
#
# Returns `{ account:, sales_quote: }`, or nil for an invoice no account owns
# (the token batches, a subscription sold elsewhere).
#
# The invoice is a `Stripe::StripeObject`: it supports `[]` but not `dig`.
class Billing::SubscriptionAccountResolver
  def self.call(invoice)
    new(invoice).call
  end

  def initialize(invoice)
    @invoice = invoice
  end

  def call
    return if token_batch?

    quote = quote_by_subscription || quote_by_metadata
    { account: quote.account, sales_quote: quote } if quote&.account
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

  # Moved under `parent.subscription_details` in the 2025-03-31 API; older
  # endpoint versions still send it at the top level.
  def subscription_details
    parent = @invoice['parent']
    (parent && parent['subscription_details']) || @invoice['subscription_details']
  end

  def subscription_id
    @invoice['subscription'].presence || (subscription_details && subscription_details['subscription'])
  end
end
