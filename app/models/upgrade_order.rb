# One purchase made on Settings → Minha assinatura: either recurring add-ons
# (paid up to the renewal) or one-off services. Each kind is paid on its own,
# because the instalment rules differ.
#
# `items` is a copy of what was bought, as the catalogue priced it:
#   [{ stripe_product_id, stripe_price_id, name, quantity, unit_amount }]
# where `unit_amount` is the list price for the customer's cycle (recurring)
# or the one-off price, in cents.
#
# An order not paid in EXPIRATION is cancelled (Billing::ExpireUpgradeOrdersJob).
# == Schema Information
#
# Table name: upgrade_orders
#
#  id                   :bigint           not null, primary key
#  amount               :integer          not null
#  asaas_invoice_url    :string
#  charge_amount        :integer          not null
#  installments         :integer          default(1), not null
#  inter_pix_payload    :text
#  inter_txid           :string
#  items                :jsonb            not null
#  kind                 :string           not null
#  months_remaining     :integer
#  paid_at              :datetime
#  payment_method       :string           not null
#  pix_discount_percent :decimal(5, 2)    default(0.0), not null
#  status               :string           default("pending"), not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  asaas_installment_id :string
#  clickup_task_id      :string
#  commercial_offer_id  :bigint
#  stripe_invoice_id    :string
#  user_id              :bigint
#
# Indexes
#
#  index_upgrade_orders_on_account_id            (account_id)
#  index_upgrade_orders_on_asaas_installment_id  (asaas_installment_id)
#  index_upgrade_orders_on_commercial_offer_id   (commercial_offer_id)
#  index_upgrade_orders_on_inter_txid            (inter_txid) UNIQUE WHERE (inter_txid IS NOT NULL)
#  index_upgrade_orders_on_status_and_created_at (status,created_at)
#  index_upgrade_orders_on_user_id               (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (commercial_offer_id => commercial_offers.id)
#  fk_rails_...  (user_id => users.id)
#
class UpgradeOrder < ApplicationRecord
  EXPIRATION = 3.days

  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :commercial_offer, optional: true

  enum :kind, { recurring: 'recurring', one_off: 'one_off' }, prefix: true
  # `stripe`: added to the customer's card subscription, charged with it.
  enum :payment_method, { pix: 'pix', card: 'card', stripe: 'stripe' }, prefix: true
  enum :status, { pending: 'pending', paid: 'paid', cancelled: 'cancelled' }, prefix: true

  validates :amount, :charge_amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :expired, -> { status_pending.where(created_at: ...EXPIRATION.ago) }

  # What the bought lines cost over one full cycle, at list price.
  def cycle_amount
    items.sum { |item| item['unit_amount'].to_i * item['quantity'].to_i }
  end

  def summary
    items.map { |item| "#{item['quantity']}× #{item['name']}" }.join(', ')
  end

  def payment_label
    return 'Cartão recorrente (assinatura Stripe)' if payment_method_stripe?
    return 'PIX à vista' if payment_method_pix?

    "Cartão #{installments}x (Asaas)"
  end
end
