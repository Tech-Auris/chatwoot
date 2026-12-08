# An upgrade was paid — by the Inter or AsaaS webhook, or at once when the
# add-on joins the customer's Stripe card subscription. Runs once per order;
# a repeated webhook finds it paid and stops.
#
#   * recurring add-ons are released now: the quantities go onto the
#     customer's subscription (and onto the inbox limit, for a channel);
#   * Stripe stays the record of what was bought: a PIX or AsaaS payment is an
#     invoice paid out of band, and a recurring add-on joins the customer's
#     Stripe subscription without a new charge (only the card subscription
#     path bills it, with the subscription);
#   * the next PIX renewal already carries the add-on;
#   * a task opens on the "Upgrade" list of the commercial team in ClickUp.
class Billing::RegisterUpgradeService
  # Product metadata naming the account limit an add-on raises (e.g. `inboxes`
  # for a channel). Only a limit the account already has is raised.
  LIMIT_METADATA_KEY = 'auris_limit'.freeze
  LIVE_SUBSCRIPTION_STATUSES = %w[active past_due trialing].freeze

  def initialize(order:, paid_via:, client: nil)
    @order = order
    @paid_via = paid_via.to_s
    @client = client
  end

  def perform
    order.with_lock do
      next if order.status_paid?

      settle_in_stripe unless paid_via == 'stripe'
      if order.kind_recurring?
        add_to_stripe_subscription
        release_items
        raise_pix_renewal
      end
      order.update!(status: :paid, paid_at: Time.current)
      Billing::UpgradeClickupTaskJob.perform_later(order.id)
    end
    order
  end

  private

  attr_reader :order, :paid_via

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  def subscription
    order.account.account_subscription
  end

  def customer_id
    order.account.stripe_customer_id
  end

  def settle_in_stripe
    return Rails.logger.info("[upgrade] order #{order.id} paid without a Stripe customer") if customer_id.blank?

    invoice = client.create_invoice(
      customer_id: customer_id,
      items: [{ description: "AurisChat — upgrade: #{order.summary}", unit_amount: order.charge_amount, quantity: 1 }],
      days_until_due: 1,
      description: order.payment_label,
      metadata: { upgrade_order_id: order.id }
    )
    client.pay_invoice_out_of_band(invoice.id, paid_via: paid_via)
    order.update!(stripe_invoice_id: invoice.id)
  end

  def release_items
    order.items.each do |item|
      subscription.add_quantity!(stripe_product_id: item['stripe_product_id'], stripe_price_id: item['stripe_price_id'],
                                 name: item['name'], quantity: item['quantity'].to_i, unit_amount: item['unit_amount'].to_i)
      raise_limit(item)
    end
  end

  def raise_limit(item)
    limits = order.account.limits || {}
    return if limits.blank?

    key = limit_keys[item['stripe_product_id']]
    return if key.blank? || limits[key].blank?

    order.account.update!(limits: limits.merge(key => limits[key].to_i + item['quantity'].to_i))
  end

  def limit_keys
    @limit_keys ||= client.list_products(active: true).data.to_h do |product|
      [product.id, (product.metadata || {})[LIMIT_METADATA_KEY].presence]
    end
  end

  # The pending PIX renewal is the next cycle the customer pays: it grows by
  # the add-on at the renewal's PIX price. The ones after it are opened with
  # the add-on already in (Sales::PixRenewalService.open_period).
  def raise_pix_renewal
    renewal = PixRenewal.status_pending.where(account: order.account).order(:due_on).last
    return if renewal.nil?

    percent = Sales::CheckoutService.pix_discount_for(subscription.billing_cycle)
    renewal.update!(amount: renewal.amount + order.cycle_amount - ((order.cycle_amount * percent) / 100.0).round)
  end

  # The add-on joins the Stripe subscription at the price of the
  # subscription's own period. Only the card subscription path bills it — with
  # the proration of the current month on the monthly plan; a recurring card
  # long plan starts on the next monthly charge. A schedule (the recurring
  # card's renewal plan) is updated instead, so the renewal keeps the add-on.
  def add_to_stripe_subscription
    stripe_subscription = find_stripe_subscription
    # On the card path the subscription is how the add-on gets charged at all.
    raise Integrations::Stripe::Client::InvalidRequest, 'Assinatura do cartão não encontrada' if stripe_subscription.nil? && paid_via == 'stripe'
    return if stripe_subscription.nil?

    schedule_id = stripe_subscription['schedule']
    order.items.each do |item|
      price_data = price_data_for(item, stripe_subscription)
      next add_to_schedule(schedule_id, price_data, item['quantity'].to_i) if schedule_id.present?

      client.create_subscription_item(subscription_id: stripe_subscription['id'], price_data: price_data,
                                      quantity: item['quantity'].to_i, proration_behavior: proration_behavior)
    end
  end

  def find_stripe_subscription
    return client.retrieve_subscription(subscription.stripe_subscription_id) if subscription.stripe_subscription_id.present?
    return if customer_id.blank?

    client.list_subscriptions(customer_id: customer_id).find { |candidate| LIVE_SUBSCRIPTION_STATUSES.include?(candidate['status']) }
  end

  def proration_behavior
    paid_via == 'stripe' && subscription.billing_cycle_monthly? ? 'create_prorations' : 'none'
  end

  def price_data_for(item, stripe_subscription)
    recurring = stripe_subscription['items']['data'][0]['price']['recurring']
    period_months = recurring['interval'] == 'year' ? recurring['interval_count'] * 12 : recurring['interval_count']
    { currency: 'brl', product: item['stripe_product_id'],
      unit_amount: (item['unit_amount'].to_i * period_months / subscription.cycle_months.to_f).round,
      recurring: { interval: recurring['interval'], interval_count: recurring['interval_count'] } }
  end

  def add_to_schedule(schedule_id, price_data, quantity)
    schedule = client.retrieve_subscription_schedule(schedule_id)
    now = Time.current.to_i
    phases = schedule['phases'].map do |phase|
      items = phase['items'].map { |line| { price: price_id_of(line['price']), quantity: line['quantity'] } }
      items << { price_data: price_data, quantity: quantity } if phase['end_date'] > now
      { items: items, start_date: phase['start_date'], end_date: phase['end_date'] }
    end
    client.update_subscription_schedule(schedule_id, { phases: phases, proration_behavior: proration_behavior })
  end

  def price_id_of(price)
    price.is_a?(String) ? price : price['id']
  end
end
