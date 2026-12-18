# What a customer can buy on Settings → Minha assinatura, read from Stripe.
#
# Only the products the team marked with `auris_self_service = true` in their
# metadata are sold here, and never a plan (`auris_category = plan`). Each one
# is offered at the price of the customer's cycle — a recurring add-on needs
# an active price that renews every 1, 6 or 12 months to match — or at its
# one-time price, as a one-off service.
#
# A price by tiers is offered at what the next unit costs this customer, given
# how many of the product they already hold (`held`); the checkout prices the
# quantity actually bought (Billing::TieredPrice).
class Billing::UpgradeCatalog
  SELF_SERVICE_KEY = 'auris_self_service'.freeze

  # `internal`: the commercial team's offer screen (CommercialOffer) sells
  # every product but the plans, not only the self-service ones.
  def initialize(billing_cycle:, held: {}, client: nil, internal: false)
    @billing_cycle = billing_cycle.to_s
    @held = held
    @client = client || Integrations::Stripe::Client.new
    @internal = internal
  end

  # [{ stripe_product_id, stripe_price_id, name, kind, unit_amount }] — plus
  # `tiers` and `tiers_mode` for a price by tiers —, recurring first, then by
  # name.
  def items
    @items ||= products.filter_map { |product| item_for(product) }
                       .sort_by { |item| [item[:kind] == 'recurring' ? 0 : 1, item[:name].downcase] }
  end

  def find(price_id)
    items.find { |item| item[:stripe_price_id] == price_id.to_s }
  end

  private

  attr_reader :billing_cycle, :held, :client, :internal

  def products
    client.list_products(active: true).data.select do |product|
      metadata = product.metadata || {}
      (internal || metadata[SELF_SERVICE_KEY].to_s == 'true') && metadata['auris_category'].to_s != 'plan'
    end
  end

  def item_for(product)
    prices = prices_by_product.fetch(product.id, [])
    recurring = prices.find { |price| cycle_price?(price) }
    price = recurring || prices.find { |candidate| candidate.recurring.blank? }
    return if price.nil?

    item = { stripe_product_id: product.id, stripe_price_id: price.id, name: product.name, kind: recurring ? 'recurring' : 'one_off' }
    return item.merge(unit_amount: price.unit_amount) if price.unit_amount.present?

    tiered_item(item, price)
  end

  def tiered_item(item, price)
    return if price.billing_scheme != 'tiered' || price.tiers.blank?

    tiers = price.tiers.map { |tier| { up_to: tier[:up_to], unit_amount: tier[:unit_amount].to_i, flat_amount: tier[:flat_amount].to_i } }
    item.merge(tiers: tiers, tiers_mode: price.tiers_mode,
               unit_amount: Billing::TieredPrice.unit_amount(tiers: tiers, mode: price.tiers_mode,
                                                             held: held.fetch(item[:stripe_product_id], 0), quantity: 1))
  end

  def prices_by_product
    @prices_by_product ||= client.list_prices.data.select(&:active).group_by(&:product)
  end

  def cycle_price?(price)
    return false if price.recurring.blank?

    months = price.recurring.interval == 'year' ? price.recurring.interval_count * 12 : price.recurring.interval_count
    months == cycle_months
  end

  def cycle_months
    AccountSubscription::CYCLE_MONTHS.fetch(billing_cycle)
  end
end
