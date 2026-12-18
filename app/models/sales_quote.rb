# A proposal built by the sales team for a prospect that is not a customer yet.
#
# It carries its own copy of what was offered — names, amounts and the discount
# breakdown — because the catalogue lives in Stripe and moves: a price archived
# next week must not change what the prospect saw and agreed to.
#
# The deal itself lives in ClickUp. This record mirrors the task id and its
# status so the report can be rendered without calling the API per row.
# == Schema Information
#
# Table name: sales_quotes
#
#  id                        :bigint           not null, primary key
#  access_code               :string           not null
#  api_integration_waived    :boolean          default(FALSE), not null
#  applied_discounts         :jsonb            not null
#  asaas_invoice_url         :string
#  asaas_payment_link_url    :string
#  billing_cycle             :integer
#  billing_name              :string
#  boleto_enabled_at         :datetime
#  card_recurring_enabled_at :datetime
#  clickup_status            :string
#  clickup_status_synced_at  :datetime
#  client_ip                 :string
#  client_user_agent         :string
#  company_document          :string
#  company_name              :string
#  currency                  :string           default("brl"), not null
#  discount_amount           :integer          default(0), not null
#  discount_summary          :string
#  fbclid                    :string
#  fbclid_captured_at        :datetime
#  inter_pix_payload         :text
#  inter_txid                :string
#  meeting_discount          :boolean          default(FALSE), not null
#  meeting_discount_amount   :integer          default(0), not null
#  payment_method            :integer
#  prospect_document         :string
#  prospect_email            :string
#  prospect_name             :string
#  prospect_phone            :string
#  public_token              :string           not null
#  reserved_until            :datetime
#  status                    :integer          default("draft"), not null
#  subtotal_amount           :integer          default(0), not null
#  token_card_waived_at      :datetime
#  total_amount              :integer          default(0), not null
#  verification_phone_last4  :string
#  waivers_amount            :integer          default(0), not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  account_id                :bigint
#  asaas_customer_id         :string
#  asaas_installment_id      :string
#  asaas_payment_link_id     :string
#  clickup_task_id           :string           not null
#  coupon_id                 :string
#  seller_id                 :bigint           not null
#  stripe_customer_id        :string
#  stripe_invoice_id         :string
#  stripe_subscription_id    :string
#  token_payment_method_id   :string
#
# Indexes
#
#  index_sales_quotes_on_account_id       (account_id)
#  index_sales_quotes_on_clickup_task_id  (clickup_task_id)
#  index_sales_quotes_on_inter_txid       (inter_txid) UNIQUE WHERE (inter_txid IS NOT NULL)
#  index_sales_quotes_on_public_token     (public_token) UNIQUE
#  index_sales_quotes_on_seller_id        (seller_id)
#  index_sales_quotes_on_status           (status)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (seller_id => users.id)
#
class SalesQuote < ApplicationRecord
  ACCESS_CODE_LENGTH = 6
  LEGACY_MEETING_DISCOUNT_LABEL = '10% reunião'.freeze

  belongs_to :seller, class_name: 'User'
  belongs_to :account, optional: true

  has_many :items, class_name: 'SalesQuoteItem', dependent: :destroy
  has_many :events, class_name: 'SalesQuoteEvent', dependent: :destroy
  has_many :terms_acceptances, dependent: :nullify
  has_many :contracts, class_name: 'SalesContract', dependent: :destroy

  # `details_confirmed` sits between `reserved` and `signed` in the
  # customer's journey: the prospect has filled name / clinic / contact /
  # document on the public page but has not accepted the terms yet.
  # Its integer value (7) is out of order because the earlier six values
  # are already in production and shifting them would rewrite every row —
  # the enum's declared order carries the lifecycle, the underlying
  # numbers only need to stay unique.
  enum :status, { draft: 0, reserved: 1, details_confirmed: 7, signed: 2, paid: 3, converted: 4, expired: 5, cancelled: 6 }
  # Boleto is a parcelled AsaaS instalment book — one boleto per month, N
  # boletos for a plan of N months (6 for semiannual, 12 for annual). Same
  # shape as the card path (which is the card auth split into N by AsaaS);
  # `billingType` picks between the two on the AsaaS side. Not offered on
  # monthly plans because a monthly PIX/boleto would mean chasing a transfer
  # every month. Boleto sits at list price like the card — the PIX à-vista
  # discount is a courtesy for a customer paying us directly, not for one
  # whose bank compensates the boleto D+1.
  # The recurring card is the middle ground on the long plans: one Stripe
  # charge a month instead of the whole total on the card limit at once.
  enum :payment_method, { pix: 0, card: 1, boleto: 2, card_recurring: 3 }, prefix: true
  enum :billing_cycle, { monthly: 0, semiannual: 1, annual: 2 }, prefix: true

  validates :public_token, presence: true, uniqueness: true
  validates :access_code, presence: true
  validates :clickup_task_id, presence: true

  # The prospect fills the CPF on the public form and (optionally) a CNPJ if
  # they want the invoice on the company. A malformed value used to travel
  # all the way to Stripe as a `br_cnpj` (or `br_cpf`) and get rejected there,
  # with the sale already closed and the customer already created without
  # the tax id — the operator had to notice and clean up. Validate on
  # change only, so a legacy row with a bad document can still receive
  # unrelated updates while a new save cannot enter an invalid value.
  validate :prospect_document_matches_cpf, if: -> { will_save_change_to_prospect_document? && prospect_document.present? }
  validate :company_document_matches_cnpj, if: -> { will_save_change_to_company_document? && company_document.present? }

  before_validation :assign_credentials, on: :create

  scope :open_deals, -> { where.not(status: [:converted, :expired, :cancelled]) }

  # Signed and not yet an account, minus the Stripe subscriptions (the monthly
  # card and the recurring card) — Stripe confirms those through the webhook.
  # Still waiting on the customer: a proposal in any of these can be cancelled,
  # and one that is cancelled stops reminding, renewing and taking payment.
  CANCELLABLE_STATUSES = %w[draft reserved details_confirmed signed].freeze

  # The Reservations grid hides cancelled proposals and deals closed on ClickUp
  # (won or lost) until the operator asks for them.
  scope :excluding_finalized, lambda { |clickup_statuses|
    where.not(status: :cancelled).where('clickup_status IS NULL OR LOWER(clickup_status) NOT IN (?)', clickup_statuses)
  }

  # Signed and not yet an account, minus the monthly card sale — that one is a
  # Stripe subscription, and Stripe confirms it through the webhook.
  scope :awaiting_manual_payment, lambda {
    where(status: :signed, account_id: nil)
      .where.not('payment_method = :card AND billing_cycle = :monthly',
                 card: payment_methods[:card], monthly: billing_cycles[:monthly])
      .where.not(payment_method: :card_recurring)
  }

  # The card for the token charges is not always possible: somebody who paid
  # the year by PIX may have none. The sales team says so, and from then on the
  # usage is charged by invoice like everything else they pay outside Stripe.
  def token_card_settled?
    token_payment_method_id.present? || token_card_waived_at.present?
  end

  # The two things the customer settles on the payment page: the subscription
  # paid, and how the token usage will be charged. Only with both does the
  # implantation start and the CRM card go to "negócio fechado"
  # (Sales::CompleteSaleService).
  def sale_complete?
    (paid? || converted?) && token_card_settled?
  end

  # Everything the contract and the invoice will need from the prospect. Until
  # it is filled, the public page keeps asking rather than moving on.
  def details_complete?
    [prospect_name, company_name, prospect_email, prospect_phone, prospect_document].all?(&:present?)
  end

  # Semiannual and annual plans sign a contract between the terms and the
  # payment, while the contract step is on (Super Admin → Commercial → Contrato).
  # A proposal that already has a contract stays on that path either way.
  def contract_required?
    return false unless billing_cycle_semiannual? || billing_cycle_annual?

    contracts.exists? || Sales::ContractSettings.enabled?
  end

  # The contract that counts: a signed one if there is any (a signature is
  # never undone by a newer attempt), otherwise the newest not cancelled.
  def current_contract
    contracts.status_signed.order(:signed_at).last || contracts.live.order(:created_at).last
  end

  def terms_signed?
    terms_acceptances.status_signed.exists?
  end

  # The reservation discount only holds while the reservation does. Past the
  # date the proposal stays reachable, at full price, until someone renews it.
  def reservation_active?
    reserved_until.present? && reserved_until.future?
  end

  # Boleto ships off by default and only reaches the public page after the
  # seller enables it from the Reservations grid — same shape as
  # `token_card_waived_at`. Adding both guards keeps monthly plans (which
  # CheckoutService already refuses) safe from a legacy row that flipped
  # this on before the constraint existed.
  def boleto_available?
    boleto_enabled_at.present? && Sales::CheckoutService.offers?('boleto', billing_cycle)
  end

  # How the customer chose to pay, as the team reads it on the Reservations
  # grid and on the CRM's `Forma de Pagamento`. The N is locked by the plan
  # (see Sales::CheckoutService.installments_for); PIX is a single transfer.
  def payment_method_label
    return 'PIX' if payment_method_pix?
    return 'Cartão' if payment_method_card? && billing_cycle_monthly?

    n = Sales::CheckoutService.installments_for(billing_cycle)
    return "Cartão #{n}x" if payment_method_card?
    return "Cartão recorrente #{n}x" if payment_method_card_recurring?

    "Boleto #{n}x" if payment_method_boleto?
  end

  # Same opt-in as the boleto, flipped on by the seller from the Reservations
  # grid.
  def card_recurring_available?
    card_recurring_enabled_at.present? && Sales::CheckoutService.offers?('card_recurring', billing_cycle)
  end

  # The meeting discount (any discount set to expire with the reservation) is
  # a courtesy from the sales conversation and only holds while the reservation
  # does. Past the deadline the customer sees the same proposal without it; a renewal that puts the reserva-
  # tion back in the future restores it automatically, because both totals
  # and summary are derived here rather than frozen with the courtesy in.
  def meeting_discount_active?
    meeting_discount && reservation_active?
  end

  def effective_total_amount
    return total_amount unless meeting_discount_must_be_removed?

    total_amount + meeting_discount_amount
  end

  def effective_discount_amount
    return discount_amount unless meeting_discount_must_be_removed?

    discount_amount - meeting_discount_amount
  end

  # Strips the discounts that only hold while the reservation does from the
  # frozen summary when they are not currently active — leaves the rest of the
  # parts (a waiver, the referral, a coupon) alone, so "cupom X + 10% reunião"
  # becomes "cupom X" and a summary that was only the meeting collapses to nil.
  def effective_discount_summary
    return discount_summary unless meeting_discount_must_be_removed?
    return nil if discount_summary.blank?

    remaining = discount_summary.split(' + ') - expiring_discount_labels
    remaining.any? ? remaining.join(' + ') : nil
  end

  # Summary parts of the discounts that end with the reservation. Proposals
  # made before discounts were configurable only had the 10% meeting one.
  def expiring_discount_labels
    labels = applied_discounts.select { |discount| discount['expires_with_reservation'] }.pluck('label')
    labels.presence || [LEGACY_MEETING_DISCOUNT_LABEL]
  end

  # True when the meeting discount was applied at creation, currently no
  # longer holds (reservation expired or missing), and there is a positive
  # portion of the frozen `discount_amount` to peel back off.
  def meeting_discount_must_be_removed?
    meeting_discount && !reservation_active? && meeting_discount_amount.positive?
  end

  # What the customer actually pays on this proposal — `total_amount` is the
  # cart total (the "list price" of the proposal after the meeting discount
  # and any product coupons). When the customer picks PIX on a semiannual or
  # annual plan, a further percent comes off; the invoice and any future
  # PIX renewal need the discounted number, or we would be billing the "à
  # vista" hint the proposal already showed and charging something else.
  # Card sales get the list price back (no PIX percent applies).
  def effective_charge_amount
    base = effective_total_amount
    return base unless payment_method_pix?

    percent = Sales::CheckoutService.pix_discount_for(billing_cycle)
    return base if percent.to_i.zero?

    base - ((base * percent) / 100.0).round
  end

  # The PIX percent baked into `effective_charge_amount`, exposed so the
  # invoice description can say what was discounted.
  def pix_discount_percent
    return 0 unless payment_method_pix?

    Sales::CheckoutService.pix_discount_for(billing_cycle).to_i
  end

  def cancellable?
    account_id.nil? && CANCELLABLE_STATUSES.include?(status)
  end

  # By hand from the Reservations grid, or when another proposal of the same
  # ClickUp deal is reserved. A payment already issued before the cancellation is
  # still honoured by the webhooks: money received wins over the cancellation.
  def cancel!(reason:, **metadata)
    update!(status: :cancelled)
    events.create!(event: 'cancelled', metadata: metadata.merge(reason: reason))
  end

  # `manual` or `replaced`, from the event `cancel!` recorded.
  def cancel_reason
    return unless cancelled?

    events.where(event: 'cancelled').order(:created_at).last&.metadata&.dig('reason')
  end

  # Both halves are sent by the seller over WhatsApp. The phone digits are what
  # a forwarded link does not carry.
  def verify_access(code:, phone_last4:)
    return false if access_code.blank?

    ActiveSupport::SecurityUtils.secure_compare(access_code.to_s, code.to_s) &&
      (verification_phone_last4.blank? ||
        ActiveSupport::SecurityUtils.secure_compare(verification_phone_last4.to_s, phone_last4.to_s))
  end

  private

  def assign_credentials
    self.public_token ||= SecureRandom.urlsafe_base64(32)
    self.access_code ||= SecureRandom.random_number(10**ACCESS_CODE_LENGTH).to_s.rjust(ACCESS_CODE_LENGTH, '0')
    self.verification_phone_last4 ||= prospect_phone.to_s.gsub(/\D/, '').last(4).presence
  end

  def prospect_document_matches_cpf
    return if BrDocumentChecksum.valid_cpf?(prospect_document)

    errors.add(:prospect_document, 'CPF inválido')
  end

  def company_document_matches_cnpj
    return if BrDocumentChecksum.valid_cnpj?(company_document)

    errors.add(:company_document, 'CNPJ inválido')
  end
end
