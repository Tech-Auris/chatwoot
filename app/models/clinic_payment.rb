# A payment received on a clinic installment, registered by hand (no gateway): amount, method,
# card brand, date and notes. Partial payments add up until the installment is paid. A refund
# (estorno) cancels it with a reason; it is never deleted.
class ClinicPayment < ApplicationRecord
  include Auditable

  # The unit's private payment methods plus the internal ones (insurer transfer, bank transfer).
  PAYMENT_METHODS = (ClinicPrivatePaymentMethod::PAYMENT_METHODS + %w[transfer insurance]).freeze
  CARD_METHODS = %w[card card_installments].freeze

  auditable only: %i[amount_cents payment_method paid_on canceled_at cancel_reason],
            label: ->(payment) { payment.clinic_installment.clinic_invoice.payer_name }

  belongs_to :account
  belongs_to :clinic_installment, inverse_of: :payments
  belongs_to :received_by, class_name: 'User', optional: true
  belongs_to :canceled_by, class_name: 'User', optional: true

  validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :payment_method, inclusion: { in: PAYMENT_METHODS }
  validates :paid_on, presence: true
  validates :cancel_reason, presence: true, if: :canceled_at?

  scope :active, -> { where(canceled_at: nil) }

  def canceled?
    canceled_at.present?
  end
end
