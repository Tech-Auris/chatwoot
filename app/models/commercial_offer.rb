# An offer the commercial team builds on Super Admin → Comercial → Ofertas for
# a customer who already has an account: recurring add-ons (paid up to the
# renewal), one-off services (setup) and/or the next renewal on another cycle,
# with discounts, courtesies or a free amount per item. The customer accepts
# and pays it on the public page (`/oferta/:token`, Sales::OffersController).
#
# Everything is priced on the server when the offer is created
# (Sales::CommercialOfferPricing) and frozen here:
#
#   * `items`: [{ kind (recurring | one_off | renewal), stripe_product_id,
#     stripe_price_id, name, quantity, unit_amount, list_amount, amount,
#     adjustment }] — `unit_amount` is the list price (of the cycle, for an
#     add-on), `list_amount` what the item would cost in this link at list
#     price and `amount` what it costs after the adjustment
#     ({ kind, value, reason, by, at }).
#   * `blocks`: per kind, { amount, pix_amount, max_installments } plus the
#     months up to the renewal (recurring) or the new cycle and due date
#     (renewal).
#
# Nothing changes on the account before the payment
# (Sales::RegisterCommercialOfferPaymentService). An offer not paid by
# `expires_at` expires (Sales::ExpireCommercialOffersJob).
# == Schema Information
#
# Table name: commercial_offers
#
#  id                   :bigint           not null, primary key
#  amount               :integer          default(0), not null
#  asaas_invoice_url    :string
#  blocks               :jsonb            not null
#  charge_amount        :integer
#  expires_at           :datetime         not null
#  installments         :integer          default(1), not null
#  inter_pix_payload    :text
#  inter_txid           :string
#  items                :jsonb            not null
#  max_installments     :integer          default(1), not null
#  paid_at              :datetime
#  paid_via             :string
#  payment_method       :string
#  pix_amount           :integer          default(0), not null
#  public_token         :string           not null
#  status               :string           default("sent"), not null
#  terms_accepted_at    :datetime
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  asaas_installment_id :string
#  created_by_id        :bigint
#
# Indexes
#
#  index_commercial_offers_on_account_id             (account_id)
#  index_commercial_offers_on_asaas_installment_id   (asaas_installment_id)
#  index_commercial_offers_on_created_by_id          (created_by_id)
#  index_commercial_offers_on_inter_txid             (inter_txid) UNIQUE WHERE (inter_txid IS NOT NULL)
#  index_commercial_offers_on_public_token           (public_token) UNIQUE
#  index_commercial_offers_on_status_and_expires_at  (status,expires_at)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (created_by_id => users.id)
#
class CommercialOffer < ApplicationRecord
  KINDS = %w[recurring one_off renewal].freeze
  VALIDITY_DAYS = [3, 7, 15, 30].freeze

  has_secure_token :public_token

  belongs_to :account
  belongs_to :created_by, class_name: 'User', optional: true
  has_many :upgrade_orders, dependent: :nullify

  enum :status, { draft: 'draft', sent: 'sent', paid: 'paid', expired: 'expired', cancelled: 'cancelled' }, prefix: true
  enum :payment_method, { pix: 'pix', card: 'card' }, prefix: true

  validates :expires_at, presence: true
  validates :items, presence: true
  validate :adjustments_have_reason

  scope :expirable, -> { status_sent.where(expires_at: ...Time.current) }

  def open?
    status_sent? && expires_at.future?
  end

  def items_of(kind)
    items.select { |item| item['kind'] == kind.to_s }
  end

  def block(kind)
    blocks[kind.to_s]
  end

  # A courtesy of everything: accepting the terms is the payment.
  def free?
    amount.zero?
  end

  def charge_for(method)
    method.to_s == 'pix' ? pix_amount : amount
  end

  def summary
    items.map { |item| item['kind'] == 'renewal' ? item['name'] : "#{item['quantity']}× #{item['name']}" }.join(', ')
  end

  def public_url
    Rails.application.routes.url_helpers.sales_offer_url(public_token, host: ENV.fetch('FRONTEND_URL', 'http://localhost:3000'))
  end

  private

  def adjustments_have_reason
    return unless items.any? { |item| item['adjustment'].present? && item.dig('adjustment', 'reason').blank? }

    errors.add(:base, 'Informe o motivo de cada desconto, cortesia ou valor livre')
  end
end
