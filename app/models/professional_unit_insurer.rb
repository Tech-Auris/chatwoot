# An insurer the professional takes in the unit (scope `listed`) or, when `excluded`, one they do
# not take, with the reason the AI gives ("o Dr. X não atende Unimed").
class ProfessionalUnitInsurer < ApplicationRecord
  include Clinic::SearchIndexable

  belongs_to :professional_unit
  belongs_to :clinic_insurer

  validates :exclusion_reason, presence: true, if: :excluded?
  validate :insurer_of_the_unit

  private

  def insurer_of_the_unit
    errors.add(:clinic_insurer_id, :invalid) if clinic_insurer && clinic_insurer.clinic_unit_id != professional_unit.clinic_unit_id
  end
end
