# Stripe objects for the monthly plan raise specs, built the way the SDK hands
# them back so nested fields (`items.data`, `price.recurring`) read the same.
# Included by hand: other Stripe specs define helpers with the same names.
module StripeBillingHelpers
  def stripe_line(id:, product:, unit_amount:, quantity: 1, interval: 'month')
    { id: id, quantity: quantity,
      price: { id: "price_#{id}", currency: 'brl', product: product, unit_amount: unit_amount,
               recurring: { interval: interval, interval_count: 1 } } }
  end

  # `options` overrides status, metadata, schedule or cancel_at_period_end.
  def stripe_subscription(id:, customer:, lines:, **options)
    Stripe::Subscription.construct_from(
      { id: id, customer: customer, status: 'active', metadata: {}, schedule: nil, cancel_at_period_end: false,
        billing_cycle_anchor: Time.zone.parse('2026-06-01 09:00 -03:00').to_i, items: { object: 'list', data: lines } }.merge(options)
    )
  end

  def stripe_product(id, name)
    Stripe::Product.construct_from(id: id, name: name)
  end
end
