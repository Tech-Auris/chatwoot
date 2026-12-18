# A procedure of the unit an insurer does NOT cover, when the insurer covers every procedure of the
# unit (`procedures_scope` all). It only counts with that rule on; a specific price line still wins.
class ClinicInsurerProcedureExclusion < ApplicationRecord
  include Auditable

  auditable account: ->(exclusion) { exclusion.clinic_insurer.clinic_unit.account_id },
            label: ->(exclusion) { "#{exclusion.clinic_insurer.name} · #{exclusion.clinic_procedure.name}" }

  belongs_to :clinic_insurer
  belongs_to :clinic_procedure

  validates :clinic_procedure_id, uniqueness: { scope: :clinic_insurer_id }
  validate :procedure_of_the_unit

  private

  def procedure_of_the_unit
    errors.add(:clinic_procedure_id, :invalid) if clinic_procedure && clinic_procedure.clinic_unit_id != clinic_insurer.clinic_unit_id
  end
end
