# What the "Cadastrar assinatura" form starts from for an account: the cycle,
# the due date and the lines of its latest Stripe subscription. Nil when the
# customer never had one. `renewing` tells Stripe still renews a subscription
# of theirs, which blocks the registration (Billing::RegisterLegacySubscriptionService).
class Billing::LegacySubscriptionSuggestion
  pattr_initialize [:account!, :client!]

  def perform
    return if latest.nil?

    {
      billing_cycle: billing_cycle,
      due_on: period_end && Time.zone.at(period_end).in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date,
      payment_method: latest.collection_method == 'charge_automatically' ? 'card' : 'pix',
      items: lines.map { |line| serialize(line) },
      renewing: subscriptions.any? { |subscription| Billing::RegisterLegacySubscriptionService.renewing_by_itself?(subscription) }
    }
  end

  private

  def subscriptions
    @subscriptions ||= client.list_subscriptions(customer_id: account.stripe_customer_id)
  end

  def latest
    subscriptions.max_by(&:created)
  end

  def lines
    latest.items.data
  end

  def period_end
    lines.first&.current_period_end
  end

  def billing_cycle
    recurring = lines.first&.price&.recurring
    return if recurring.nil?

    months = recurring.interval == 'year' ? recurring.interval_count * 12 : recurring.interval_count
    AccountSubscription::CYCLE_MONTHS.key(months) if recurring.interval.in?(%w[month year]) && months > 1
  end

  def serialize(line)
    { stripe_product_id: line.price.product, name: product_names[line.price.product], quantity: line.quantity || 1,
      unit_amount: line.price.unit_amount }
  end

  def product_names
    @product_names ||= client.retrieve_products(lines.map { |line| line.price.product }).to_h { |product| [product.id, product.name] }
  end
end
