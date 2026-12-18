# The one place that says who is an "older monthly" customer: a paired account
# whose Stripe subscription charges every line monthly and was started by hand,
# neither by a proposal nor by the renewal page. Used by the daily scan of the
# overdue ones, by Financeiro → Assinaturas and by the card registration.
module Billing::LegacyMonthlySubscription
  # A cancelled subscription no longer puts anybody on the ladder.
  LIVE_STATUSES = %w[active trialing past_due unpaid].freeze

  module_function

  def among(subscriptions)
    candidates = subscriptions.select { |subscription| monthly?(subscription) && subscription.metadata&.[]('sales_quote_id').blank? }
    ids = candidates.map(&:id)
    sold = SalesQuote.where(stripe_subscription_id: ids).pluck(:stripe_subscription_id) +
           AccountSubscription.where(stripe_subscription_id: ids).pluck(:stripe_subscription_id)
    candidates.reject { |subscription| sold.include?(subscription.id) }
  end

  def for_account(account, client:)
    return [] if account.stripe_customer_id.blank?

    among(client.list_subscriptions(customer_id: account.stripe_customer_id))
  end

  def live?(subscription)
    LIVE_STATUSES.include?(subscription.status)
  end

  def monthly?(subscription)
    recurrings = subscription.items.data.map { |item| item.price&.recurring }
    recurrings.any? && recurrings.all? { |recurring| recurring && recurring.interval == 'month' && recurring.interval_count == 1 }
  end
end
