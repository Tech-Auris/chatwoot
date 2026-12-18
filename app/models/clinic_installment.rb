# An installment (parcela) of a clinic invoice, paid by one or more payments. "Vencido" is not a
# status: it is an open or partially paid installment due before today (`overdue?`).
class ClinicInstallment < ApplicationRecord
  include Auditable

  auditable only: %i[due_on amount_cents status], account: ->(installment) { installment.clinic_invoice.account_id },
            label: ->(installment) { "#{installment.clinic_invoice.payer_name} #{installment.number}" }

  belongs_to :clinic_invoice, inverse_of: :installments
  has_many :payments, -> { order(:paid_on, :id) }, class_name: 'ClinicPayment', dependent: :destroy, inverse_of: :clinic_installment

  enum :status, { open: 0, partially_paid: 1, paid: 2, canceled: 3 }

  validates :amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :due_on, presence: true

  scope :active, -> { where.not(status: :canceled) }
  scope :overdue, -> { where(status: %i[open partially_paid]).where(due_on: ...Date.current) }

  def remaining_cents
    [amount_cents - paid_cents, 0].max
  end

  def overdue?(today = Date.current)
    (open? || partially_paid?) && due_on < today
  end

  # The status a screen shows: the stored one, or `overdue` when past due and not paid.
  def display_status
    overdue? ? 'overdue' : status
  end

  def recalculate!
    self.paid_cents = payments.active.sum(:amount_cents)
    self.status = next_status unless canceled?
    save!
  end

  private

  def next_status
    return :paid if amount_cents.positive? && paid_cents >= amount_cents
    return :partially_paid if paid_cents.positive?

    :open
  end
end
