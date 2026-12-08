# What a customer can buy on Settings → Minha assinatura, read from Stripe.
#
# Only the products the team marked with `auris_self_service = true` in their
# metadata are sold here, and never a plan (`auris_category = plan`). Each one
# is offered at the price of the customer's cycle — a recurring add-on needs
# an active price that renews every 1, 6 or 12 months to match — or at its
# one-time price, as a one-off service.
class Billing::UpgradeCatalog
  SELF_SERVICE_KEY = 'auris_self_service'.freeze

  def initialize(billing_cycle:, client: nil)
    @billing_cycle = billing_cycle.to_s
    @client = client || Integrations::Stripe::Client.new
  end

  # [{ stripe_product_id, stripe_price_id, name, kind, unit_amount }], recurring
  # first, then by name.
  def items
    @items ||= products.filter_map { |product| item_for(product) }
                       .sort_by { |item| [item[:kind] == 'recurring' ? 0 : 1, item[:name].downcase] }
  end

  def find(price_id)
    items.find { |item| item[:stripe_price_id] == price_id.to_s }
  end

  private

  attr_reader :billing_cycle, :client

  def products
    client.list_products(active: true).data.select do |product|
      metadata = product.metadata || {}
      metadata[SELF_SERVICE_KEY].to_s == 'true' && metadata['auris_category'].to_s != 'plan'
    end
  end

  def item_for(product)
    prices = prices_by_product.fetch(product.id, [])
    recurring = prices.find { |price| cycle_price?(price) }
    price = recurring || prices.find { |candidate| candidate.recurring.blank? }
    return if price&.unit_amount.nil?

    { stripe_product_id: product.id, stripe_price_id: price.id, name: product.name,
      kind: recurring ? 'recurring' : 'one_off', unit_amount: price.unit_amount }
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
