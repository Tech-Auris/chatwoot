# Contas a receber of the clinic (Padrão plan), not the Auris subscription billing (Billing::,
# Financial::). An invoice (cobrança) is owed by a patient or by an insurer and is paid in
# installments (ClinicInstallment) through payments (ClinicPayment). It is born from:
#   - an attended private appointment: one installment due on the day (Receivables::CreateFromAppointmentService);
#   - an attended insurance appointment: an item of the insurer's invoice of that month (`competence_month`),
#     due after the insurer's payment term;
#   - an approved proposal: the installments the patient approved (Receivables::CreateFromQuoteService);
#   - by hand ("Nova cobrança"), with no source.
# Nothing is deleted: a canceled invoice keeps its reason and stays in the activity log.
class ClinicInvoice < ApplicationRecord
  include Auditable

  auditable only: %i[status total_cents cancel_reason description], label: ->(invoice) { invoice.payer_name }

  class InvalidOperation < StandardError; end

  belongs_to :account
  belongs_to :clinic_unit
  belongs_to :patient, optional: true
  belongs_to :clinic_insurer, optional: true
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :canceled_by, class_name: 'User', optional: true
  has_many :items, -> { order(:id) }, class_name: 'ClinicInvoiceItem', dependent: :destroy, inverse_of: :clinic_invoice
  has_many :installments, -> { order(:number) }, class_name: 'ClinicInstallment', dependent: :destroy, inverse_of: :clinic_invoice
  has_many :payments, through: :installments

  enum :payer_kind, { patient: 0, insurer: 1 }, prefix: :payer
  enum :status, { open: 0, partially_paid: 1, paid: 2, canceled: 3 }

  validates :patient, presence: true, if: :payer_patient?
  validates :clinic_insurer, presence: true, if: :payer_insurer?
  validates :cancel_reason, presence: true, if: :canceled?
  validate :records_of_the_account

  scope :active, -> { where.not(status: :canceled) }

  def payer_name
    payer_insurer? ? clinic_insurer&.name : patient&.display_name
  end

  # Brings the paid amounts and statuses up to date after a payment, a refund or a new item.
  def recalculate!
    installments.each(&:recalculate!)
    update!(status: invoice_status) unless canceled?
    distribute_to_appointments
  end

  def cancel!(reason:, user:)
    raise InvalidOperation, I18n.t('errors.clinic_invoices.cancel_reason_required') if reason.blank?
    raise InvalidOperation, I18n.t('errors.clinic_invoices.has_payments') if payments.active.exists?

    transaction do
      update!(status: :canceled, cancel_reason: reason, canceled_at: Time.current, canceled_by: user)
      installments.each { |installment| installment.update!(status: :canceled) }
    end
  end

  private

  def invoice_status
    states = installments.map(&:status)
    return :paid if states.any? && states.all?('paid')

    installments.sum(&:paid_cents).positive? ? :partially_paid : :open
  end

  # `appointment_procedures.amount_paid_cents` keeps being filled (the API readers use it): the
  # invoice's paid total goes to its appointment items in order, each up to its amount.
  def distribute_to_appointments
    linked = items.select(&:appointment_procedure_id)
    return if linked.empty?

    left = canceled? ? 0 : installments.sum(&:paid_cents)
    linked.each do |item|
      share = left.clamp(0, item.amount_cents)
      left -= share
      item.appointment_procedure.update!(amount_paid_cents: share)
    end
  end

  def records_of_the_account
    errors.add(:clinic_unit_id, :invalid) if clinic_unit && clinic_unit.account_id != account_id
    errors.add(:patient_id, :invalid) if patient && patient.account_id != account_id
    errors.add(:clinic_insurer_id, :invalid) if clinic_insurer && clinic_insurer.clinic_unit_id != clinic_unit_id
  end
end
