# What a license renewal (LicenseRenewal) costs.
#
# Clause 9.2: the renewal is charged at the list price in force on the renewal
# date, without the proposal's discount and without the setup fee, for what the
# customer holds (the plan and add-ons of AccountSubscription). Each line is
# priced at the active Stripe price of the customer's cycle — by tiers when the
# price has them —, falling back to the price the subscription recorded when the
# product has no price for the cycle.
#
# The consultant may negotiate another amount (`amount_override`), and once the
# customer picks how to pay the amount is frozen on the period (`amount`). PIX
# takes the same discount as the sale (5% semiannual, 10% annual); the card is
# split in as many interest-free parcels as the months of the cycle.
class Billing::RenewalPricing
  Line = Struct.new(:name, :quantity, :amount, keyword_init: true)
  Item = Struct.new(:stripe_product_id, :name, :quantity, :unit_amount, keyword_init: true)

  # `extra_items`: [{ stripe_product_id:, name:, quantity:, unit_amount: }] the
  # customer is buying with the renewal (a commercial offer), priced as if
  # already held.
  def initialize(renewal, client: nil, extra_items: [])
    @renewal = renewal
    @client = client
    @extra_items = extra_items
  end

  def lines
    @lines ||= items.map { |item| Line.new(name: item.name, quantity: item.quantity, amount: line_amount(item)) }
  end

  def list_total
    lines.any? ? lines.sum(&:amount) : renewal.amount
  end

  # The cycle's amount before the PIX discount.
  def total
    return renewal.amount if renewal.payment_chosen?

    renewal.amount_override || list_total
  end

  def pix_discount_percent
    Sales::CheckoutService.pix_discount_for(renewal.billing_cycle)
  end

  def pix_amount
    total - ((total * pix_discount_percent) / 100.0).round
  end

  def installments
    Sales::CheckoutService.installments_for(renewal.billing_cycle)
  end

  def installment_amount
    (total / installments.to_f).round
  end

  # What the provider charges for the chosen method.
  def charge_for(payment_method)
    payment_method.to_s == 'pix' ? pix_amount : total
  end

  private

  attr_reader :renewal, :extra_items

  def items
    lines = held_items.map { |item| Item.new(**item.slice(:stripe_product_id, :name, :quantity, :unit_amount).symbolize_keys) }
    extra_items.each do |extra|
      line = lines.find { |candidate| candidate.stripe_product_id.present? && candidate.stripe_product_id == extra[:stripe_product_id] }
      next line.quantity += extra[:quantity] if line

      lines << Item.new(**extra.slice(:stripe_product_id, :name, :quantity, :unit_amount))
    end
    lines
  end

  def held_items
    renewal.account.account_subscription&.items&.select { |item| item.quantity.positive? } || []
  end

  def line_amount(item)
    price = cycle_price(item.stripe_product_id)
    return item.unit_amount * item.quantity if price.nil?
    return price.unit_amount * item.quantity if price.unit_amount.present?

    tiers = price.tiers.map { |tier| { up_to: tier[:up_to], unit_amount: tier[:unit_amount].to_i, flat_amount: tier[:flat_amount].to_i } }
    Billing::TieredPrice.total(tiers: tiers, mode: price.tiers_mode, quantity: item.quantity)
  end

  def cycle_price(product_id)
    return if product_id.blank?

    client.list_prices(product_id: product_id).data.find do |price|
      price.active && price.recurring.present? && months(price.recurring) == cycle_months &&
        (price.unit_amount.present? || price.tiers.present?)
    end
  end

  def months(recurring)
    recurring.interval == 'year' ? recurring.interval_count * 12 : recurring.interval_count
  end

  def cycle_months
    LicenseRenewal.months_for(renewal.billing_cycle)
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
