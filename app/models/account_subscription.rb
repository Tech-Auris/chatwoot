# What a customer has contracted: the plan, the cycle it renews on, how it is
# paid and the recurring lines (plan and add-ons) with their quantities.
#
# Born from the converted proposal (Sales::ConvertQuoteService, and the
# `subscriptions:backfill` task for the accounts converted before it) and kept
# up to date by the upgrades the customer buys on Settings → Minha assinatura.
# The Stripe subscription, when there is one, carries the same lines.
# == Schema Information
#
# Table name: account_subscriptions
#
#  id                     :bigint           not null, primary key
#  billing_cycle          :string           not null
#  cycle_started_on       :date             not null
#  payment_method         :string           not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#  sales_quote_id         :bigint
#  stripe_subscription_id :string
#
# Indexes
#
#  index_account_subscriptions_on_account_id      (account_id) UNIQUE
#  index_account_subscriptions_on_sales_quote_id  (sales_quote_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (sales_quote_id => sales_quotes.id)
#
class AccountSubscription < ApplicationRecord
  CYCLE_MONTHS = { 'monthly' => 1, 'semiannual' => 6, 'annual' => 12 }.freeze

  belongs_to :account
  belongs_to :sales_quote, optional: true
  has_many :items, class_name: 'AccountSubscriptionItem', dependent: :destroy

  enum :billing_cycle, { monthly: 'monthly', semiannual: 'semiannual', annual: 'annual' }, prefix: true
  enum :payment_method, { pix: 'pix', card: 'card', boleto: 'boleto', card_recurring: 'card_recurring' }, prefix: true

  validates :cycle_started_on, presence: true

  # The recurring lines of a converted proposal; the setup fee and the other
  # one-off lines were paid once and are not part of what renews. Idempotent:
  # an account keeps the record it already has. A proposal with no cycle or no
  # payment method has nothing to renew and gets none.
  def self.from_quote!(quote, started_on: Date.current)
    return quote.account.account_subscription if quote.account.account_subscription.present?
    return if quote.billing_cycle.blank? || quote.payment_method.blank?

    transaction do
      subscription = create!(account: quote.account, sales_quote: quote, billing_cycle: quote.billing_cycle,
                             payment_method: quote.payment_method, cycle_started_on: started_on,
                             stripe_subscription_id: quote.stripe_subscription_id)
      subscription.copy_recurring_items(quote)
      subscription
    end
  end

  def copy_recurring_items(quote)
    quote.items.select { |item| item.recurring_interval.present? }.each do |item|
      items.create!(stripe_product_id: item.stripe_product_id, stripe_price_id: item.stripe_price_id,
                    name: item.name, kind: item.kind, quantity: item.quantity, unit_amount: item.unit_amount)
    end
  end

  def cycle_months
    CYCLE_MONTHS.fetch(billing_cycle)
  end

  # The next anniversary of the cycle after `today`.
  def renews_on(today = Date.current)
    cycles = 1
    cycles += 1 while cycle_started_on + (cycles * cycle_months).months <= today
    cycle_started_on + (cycles * cycle_months).months
  end

  # Stripe charges the card every month: the monthly plan and the recurring
  # card. An add-on joins that subscription instead of being paid apart.
  def stripe_recurring?
    payment_method_card_recurring? || (payment_method_card? && billing_cycle_monthly?)
  end

  # What one full cycle costs, at the list price of each line.
  def cycle_amount
    items.sum { |item| item.unit_amount * item.quantity }
  end

  # How many of each product the customer holds, across the plan and add-ons —
  # what a price by tiers counts from.
  def held_quantities
    items.group(:stripe_product_id).sum(:quantity)
  end

  # An upgrade adds to the line of the same product, or opens one. The line
  # keeps the average price of its units, so the cycle amount stays right when
  # the new ones cost less (a price by tiers).
  def add_quantity!(stripe_product_id:, stripe_price_id:, name:, quantity:, unit_amount:)
    item = items.find_or_initialize_by(stripe_product_id: stripe_product_id, kind: 'addon') do |line|
      line.assign_attributes(stripe_price_id: stripe_price_id, name: name, unit_amount: unit_amount, quantity: 0)
    end
    total = item.quantity + quantity
    item.update!(quantity: total, unit_amount: (((item.unit_amount * item.quantity) + (unit_amount * quantity)).to_r / total).round)
    item
  end

  # What the paid recurring upgrades add to every renewal, PIX-discounted like
  # the renewal itself (Sales::PixRenewalService).
  def upgrade_renewal_amount
    percent = Sales::CheckoutService.pix_discount_for(billing_cycle)
    full = account.upgrade_orders.kind_recurring.status_paid.sum(&:cycle_amount)
    full - ((full * percent) / 100.0).round
  end
end
