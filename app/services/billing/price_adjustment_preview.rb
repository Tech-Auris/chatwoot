# What a raise of a monthly plan does to each customer, before it is scheduled.
#
# Every active monthly Stripe subscription of a paired account is looked at and
# its plan line found:
#   * a subscription started by a proposal checkout (`metadata.sales_quote_id`)
#     carries inline prices, one per proposal line, with the discounts baked in.
#     The plan line is the one named after the proposal's plan item, and the
#     proposal must have sold the product being adjusted;
#   * a subscription created by hand on Financeiro → Assinaturas uses catalog
#     prices, so the plan line is the one priced from the product itself.
#
# The line moves by the same ratio as the table price, which keeps whatever
# discount the customer has: 10% off R$ 500 → R$ 550 goes from R$ 450 to R$ 495.
# A subscription whose plan line can't be told apart is returned for review,
# with a suggestion on its largest line.
class Billing::PriceAdjustmentPreview
  ACTIVE_STATUSES = %w[active trialing past_due].freeze

  pattr_initialize [:product_id!, :old_unit_amount!, :new_unit_amount!, :client]

  def rows
    @rows ||= monthly_subscriptions.filter_map { |subscription| row_for(subscription) }
  end

  # Subscriptions whose Stripe customer isn't paired with any account: nobody
  # to e-mail, so they stay out of the raise.
  def unlinked_count
    monthly_subscriptions.count { |subscription| accounts_by_customer[subscription.customer].nil? }
  end

  private

  def row_for(subscription)
    account = accounts_by_customer[subscription.customer]
    return if account.nil?

    candidates = plan_lines(subscription)
    return if candidates.nil?

    base = { account_id: account.id, account_name: account.name, stripe_subscription_id: subscription.id,
             manual: quote_id(subscription).nil?, billing_day: billing_day(subscription) }
    return base.merge(line_attributes(candidates.first), state: 'ok') if candidates.one?

    review_row(base, subscription)
  end

  # nil when the subscription is not on the product being adjusted at all.
  def plan_lines(subscription)
    items = subscription.items.data
    return items.select { |item| item.price.product == product_id } unless quote_id(subscription)

    quote = quote_for(subscription)
    return [] if quote.nil?
    return unless quote.billing_cycle_monthly?

    quote_plan_lines(quote, items)
  end

  # The checkout names each line after the proposal item (see
  # Sales::CheckoutService#line_name).
  def quote_plan_lines(quote, items)
    plan = quote.items.find { |item| item.kind_plan? && item.recurring_interval.present? }
    return [] if plan.nil?
    return if plan.stripe_product_id != product_id

    name = plan.quantity > 1 ? "#{plan.name} (#{plan.quantity}×)" : plan.name
    items.select { |item| product_names[item.price.product] == name }
  end

  # The day of the month the subscription invoices on.
  def billing_day(subscription)
    Time.zone.at(subscription.billing_cycle_anchor).in_time_zone(PriceAdjustment::TIMEZONE).day
  end

  def review_row(base, subscription)
    lines = subscription.items.data.map { |item| line_attributes(item).merge(name: product_names[item.price.product]) }
    suggested = lines.max_by { |line| line[:old_amount] * line[:quantity] }

    base.merge(suggested.except(:name), state: 'review', lines: lines)
  end

  def line_attributes(item)
    { stripe_subscription_item_id: item.id, quantity: item.quantity || 1, old_amount: item.price.unit_amount,
      new_amount: adjusted(item.price.unit_amount) }
  end

  def adjusted(amount)
    (amount * new_unit_amount.to_r / old_unit_amount).round
  end

  # Monthly means every line bills once a month. A long plan paid by recurring
  # card is monthly too, but runs on a schedule of its own and is out of scope,
  # and so is a subscription already set to end.
  def monthly_subscriptions
    @monthly_subscriptions ||= client.list_subscriptions.select do |subscription|
      ACTIVE_STATUSES.include?(subscription.status) && subscription.schedule.blank? &&
        !subscription.cancel_at_period_end && monthly?(subscription)
    end
  end

  def monthly?(subscription)
    subscription.items.data.all? do |item|
      item.price.recurring&.interval == 'month' && (item.price.recurring.interval_count || 1) == 1
    end
  end

  def accounts_by_customer
    @accounts_by_customer ||= Account.where(stripe_customer_id: monthly_subscriptions.map(&:customer)).index_by(&:stripe_customer_id)
  end

  def quote_id(subscription)
    subscription.metadata.to_h.with_indifferent_access[:sales_quote_id].presence
  end

  def quote_for(subscription)
    quotes[quote_id(subscription).to_i]
  end

  def quotes
    @quotes ||= SalesQuote.where(id: monthly_subscriptions.filter_map { |subscription| quote_id(subscription) })
                          .includes(:items).index_by(&:id)
  end

  # Inline checkout prices point at products that never appear in the catalog
  # listing, so their names are fetched by id.
  def product_names
    @product_names ||= begin
      ids = monthly_subscriptions.flat_map { |subscription| subscription.items.data.map { |item| item.price.product } }.uniq
      ids.each_slice(Integrations::Stripe::Client::PRODUCT_LIST_LIMIT)
         .flat_map { |slice| client.retrieve_products(slice) }
         .to_h { |product| [product.id, product.name] }
    end
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
