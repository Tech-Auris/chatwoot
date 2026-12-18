# A procedure of an appointment. From the sync: the procedure the patient closed at the visit,
# with the total paid for it (`amount_paid_cents`). From the Agenda (Padrão plan): the clinic
# procedure booked, who pays (`payer_kind` particular or insurance, with the payment method or
# the insurer and plan) and the expected price (`amount_cents`, from Pricing::ResolveService).
class AppointmentProcedure < ApplicationRecord
  PAYER_KINDS = %w[particular insurance].freeze

  belongs_to :appointment
  belongs_to :account
  belongs_to :clinic_procedure, optional: true
  belongs_to :clinic_insurer, optional: true
  belongs_to :clinic_insurance_plan, optional: true
  belongs_to :clinic_private_payment_method, optional: true

  validates :payer_kind, inclusion: { in: PAYER_KINDS }, allow_nil: true
  validates :clinic_insurer, presence: true, if: -> { payer_kind == 'insurance' }
end
