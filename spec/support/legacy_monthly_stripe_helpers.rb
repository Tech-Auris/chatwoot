# Stripe objects of an older monthly customer, as the SDK hands them back.
module LegacyMonthlyStripeHelpers
  def monthly_subscription(id: 'sub_1', customer: 'cus_1', **attributes)
    monthly = { price: { unit_amount: 59_900, currency: 'brl', product: 'prod_1', recurring: { interval: 'month', interval_count: 1 } } }
    Stripe::Subscription.construct_from({ id: id, customer: customer, status: 'past_due', metadata: {},
                                          items: { data: [monthly] } }.merge(attributes))
  end

  # Sent to the customer and late, unless said otherwise.
  def subscription_invoice(id: 'in_1', subscription: 'sub_1', **attributes)
    Stripe::Invoice.construct_from({ id: id, customer: 'cus_1', status: 'open', attempted: false, created: 20.days.ago.to_i,
                                     due_date: 2.days.ago.to_i, amount_remaining: 59_900, currency: 'brl', collection_method: 'send_invoice',
                                     hosted_invoice_url: "https://invoice.stripe.com/#{id}",
                                     parent: { subscription_details: { subscription: subscription } } }.merge(attributes))
  end

  def card_invoice(**)
    subscription_invoice(due_date: nil, attempted: true, collection_method: 'charge_automatically', **)
  end
end
