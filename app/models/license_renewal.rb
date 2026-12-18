# One license period of a semiannual or annual customer who pays by hand: PIX
# (Banco Inter), card in instalments or boleto (AsaaS). A recurring card
# renews itself in Stripe and has no period here.
#
# Periods form a chain: paying one opens the next (same date + one cycle), a
# cancelled one ends it. The customer pays on the public renewal page
# (`public_token`, Sales::RenewalsController), at the list price of what they
# hold (Billing::RenewalPricing) unless the consultant negotiated another
# amount (`amount_override`). Once the customer picks how to pay, `amount` and
# `payment_method` are frozen so the Inter / AsaaS charge matches what they saw.
#
# `reminders_sent` keeps which notices already went out ('15', '5', '1') and
# when the unpaid period entered the delinquency ladder ('ladder').
# == Schema Information
#
# Table name: license_renewals
#
#  id                         :bigint           not null, primary key
#  amount                     :integer          not null
#  amount_override            :integer
#  asaas_invoice_url          :string
#  billing_cycle              :string
#  boleto_enabled_at          :datetime
#  cancel_reason              :string
#  cancelled_at               :datetime
#  card_recurring_enabled_at  :datetime
#  due_on                     :date             not null
#  hosted_invoice_url         :string
#  inter_pix_payload          :text
#  override_reason            :string
#  paid_at                    :datetime
#  paid_via                   :string
#  payment_method             :string
#  public_token               :string
#  reminders_sent             :jsonb            not null
#  status                     :integer          default("pending"), not null
#  terms_accepted_at          :datetime
#  created_at                 :datetime         not null
#  updated_at                 :datetime         not null
#  account_id                 :bigint           not null
#  asaas_installment_id       :string
#  inter_txid                 :string
#  sales_contract_id          :bigint
#  sales_quote_id             :bigint
#  stripe_checkout_session_id :string
#  stripe_invoice_id          :string
#
# Indexes
#
#  index_license_renewals_on_account_id            (account_id)
#  index_license_renewals_on_asaas_installment_id  (asaas_installment_id)
#  index_license_renewals_on_inter_txid            (inter_txid) UNIQUE WHERE (inter_txid IS NOT NULL)
#  index_license_renewals_on_public_token          (public_token) UNIQUE
#  index_license_renewals_on_sales_quote_id        (sales_quote_id)
#  index_license_renewals_on_status_and_due_on     (status,due_on)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (sales_quote_id => sales_quotes.id)
#
class LicenseRenewal < ApplicationRecord
  # How far ahead a period starts being flagged on the Super Admin screen.
  ALERT_WINDOW_DAYS = 15
  # The notices before the due date, in days left.
  REMINDER_DAYS = [15, 5, 1].freeze
  # Clause 9.4: a renewal can be cancelled within 7 days of the payment.
  CANCELLATION_DAYS = 7

  CYCLE_MONTHS = AccountSubscription::CYCLE_MONTHS
  PAYMENT_METHODS = %w[pix card boleto card_recurring].freeze

  has_secure_token :public_token

  belongs_to :account
  belongs_to :sales_quote, optional: true
  belongs_to :sales_contract, optional: true

  enum :status, { pending: 0, invoiced: 1, paid: 2, cancelled: 3 }, prefix: true

  validates :due_on, :amount, presence: true
  validates :payment_method, inclusion: { in: PAYMENT_METHODS }, allow_nil: true

  scope :open_periods, -> { where(status: [:pending, :invoiced]) }
  scope :alerting, -> { open_periods.where(due_on: ..Date.current + ALERT_WINDOW_DAYS) }
  scope :overdue, -> { open_periods.where(due_on: ...Date.current) }

  def self.months_for(billing_cycle)
    CYCLE_MONTHS.fetch(billing_cycle.to_s, 1)
  end

  # Days are counted on the customers' calendar, as in the delinquency ladder.
  def self.today
    Time.current.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date
  end

  # The open period the platform warns about, for an account.
  def self.current_for(account)
    open_periods.where(account: account).order(:due_on).first
  end

  def open?
    status_pending? || status_invoiced?
  end

  def overdue?
    open? && due_on < Date.current
  end

  # The cycle of this period: set when the customer moves to another one on
  # renewal (a commercial offer), the subscription's cycle otherwise.
  def billing_cycle
    self[:billing_cycle].presence || account.account_subscription&.billing_cycle || sales_quote&.billing_cycle
  end

  # Days until the due date on the customer's calendar; negative once it passed.
  def days_left(today = LicenseRenewal.today)
    (due_on - today).to_i
  end

  # What the platform shows: `upcoming` (15 to 6 days left), `soon` (5 to 1),
  # `expired` (from the due date until the suspension), nil otherwise.
  def phase(today = LicenseRenewal.today)
    return unless open?

    days = days_left(today)
    if days > ALERT_WINDOW_DAYS then nil
    elsif days > 5 then 'upcoming'
    elsif days.positive? then 'soon'
    else
      'expired'
    end
  end

  def payment_chosen?
    payment_method.present?
  end

  def boleto_available?
    boleto_enabled_at.present?
  end

  def card_recurring_available?
    card_recurring_enabled_at.present?
  end

  def cancellable?
    open? || (status_paid? && paid_at.present? && paid_at >= CANCELLATION_DAYS.days.ago)
  end

  def public_url
    Rails.application.routes.url_helpers.sales_renewal_url(public_token, host: ENV.fetch('FRONTEND_URL', 'http://localhost:3000'))
  end

  def customer_name
    sales_quote&.company_name.presence || sales_quote&.prospect_name.presence || account.name
  end
end
