# A patient's insurance card (carteirinha) on the Prontuário Auris: the insurer and plan come from
# the clinic's registry (Configurações › Clínica), plus the card number, validity and holder name
# (blank when the patient is the holder). Only the number is required; the insurer's optional card
# rule adds the digit range and a required validity. An expired card is only flagged (`expired?`),
# never refused. Only one card of the patient is the primary one.
class PatientInsurance < ApplicationRecord
  include Auditable

  auditable account: ->(insurance) { insurance.patient.account_id }, filtered: %i[card_number],
            label: ->(insurance) { "#{insurance.patient.display_name} · #{insurance.insurer.name}" }

  belongs_to :patient
  belongs_to :insurer, class_name: 'ClinicInsurer'
  belongs_to :insurance_plan, class_name: 'ClinicInsurancePlan', optional: true

  before_validation :normalize_card_number
  normalizes :holder_name, with: ->(name) { name.squish.presence }
  validates :card_number, presence: true, uniqueness: { scope: %i[patient_id insurer_id] }
  validate :insurer_in_account
  validate :plan_of_insurer
  validate :card_digits, if: -> { insurer && card_number }
  validates :card_valid_until, presence: true, if: -> { insurer&.card_validity_required? }
  after_save :unset_other_primaries, if: -> { primary? && saved_change_to_primary? }

  def expired?
    card_valid_until.present? && card_valid_until < Time.zone.today
  end

  private

  def normalize_card_number
    self.card_number = card_number.to_s.gsub(/\s/, '').presence
  end

  def insurer_in_account
    errors.add(:insurer_id, :invalid) if insurer && patient && insurer.clinic_unit.account_id != patient.account_id
  end

  def plan_of_insurer
    errors.add(:insurance_plan_id, :invalid) if insurance_plan && insurance_plan.clinic_insurer_id != insurer_id
  end

  def card_digits
    digits = card_number.count('0-9')
    min, max = insurer.values_at(:card_min_digits, :card_max_digits)
    errors.add(:card_number, :too_short, count: min) if min && digits < min
    errors.add(:card_number, :too_long, count: max) if max && digits > max
  end

  def unset_other_primaries
    patient.insurances.where.not(id: id).where(primary: true).update_all(primary: false) # rubocop:disable Rails/SkipsModelValidations
  end
end
