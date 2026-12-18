# A price line (PPCP) of a professional in a unit: procedure × private (no insurer) or insurer, with
# a plan only when the price differs from the insurer's. The price is a state: `amount`, `on_request`,
# `free`, `covered` (by the insurer, nothing for the patient), `copay` (amount = what the patient
# pays) or `not_covered`. Only the unit's procedures and insurers the professional takes.
class ProfessionalPrice < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  PRICE_STATES = %w[amount on_request free covered copay not_covered].freeze
  INSURANCE_ONLY = %w[covered copay not_covered].freeze

  auditable account: ->(price) { price.professional_unit.professional.account_id },
            label: ->(price) { "#{price.professional_unit.professional.name} · #{price.clinic_procedure.name}" }

  belongs_to :professional_unit
  belongs_to :clinic_procedure
  belongs_to :clinic_insurer, optional: true
  belongs_to :clinic_insurance_plan, optional: true
  # A private line in one of the unit's extra price tables (nil = the standard private price).
  belongs_to :clinic_price_table, optional: true

  validates :price_state, inclusion: { in: PRICE_STATES }
  validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }, if: -> { price_state.in?(%w[amount copay]) }
  # One line per combination; also a unique index (NULLS NOT DISTINCT).
  validates :clinic_procedure_id, uniqueness: { scope: %i[professional_unit_id clinic_insurer_id clinic_insurance_plan_id clinic_price_table_id] }
  validate :procedure_of_the_unit
  validate :insurer_taken
  validate :plan_of_the_insurer
  validate :state_fits_the_payer
  validate :table_of_the_unit

  before_save -> { self.amount_cents = nil unless price_state.in?(%w[amount copay]) }

  scope :active, -> { where(active: true) }

  private

  def procedure_of_the_unit
    errors.add(:clinic_procedure_id, :invalid) if clinic_procedure && clinic_procedure.clinic_unit_id != professional_unit.clinic_unit_id
  end

  def insurer_taken
    errors.add(:clinic_insurer_id, :invalid) if clinic_insurer && !professional_unit.accepts?(clinic_insurer)
  end

  def plan_of_the_insurer
    return if clinic_insurance_plan.nil?

    errors.add(:clinic_insurance_plan_id, :invalid) unless clinic_insurer && clinic_insurance_plan.clinic_insurer_id == clinic_insurer_id
  end

  def table_of_the_unit
    return if clinic_price_table.nil?

    errors.add(:clinic_price_table_id, :invalid) if clinic_insurer || clinic_price_table.clinic_unit_id != professional_unit.clinic_unit_id
  end

  def state_fits_the_payer
    errors.add(:price_state, :invalid) if clinic_insurer.nil? && price_state.in?(INSURANCE_ONLY)
  end
end
