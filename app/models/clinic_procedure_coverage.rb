# An insurer plan a procedure takes when no specific professional is needed (with one, the plans hang
# on the professional's price lines). No plan = every plan of the insurer.
class ClinicProcedureCoverage < ApplicationRecord
  belongs_to :clinic_procedure
  belongs_to :clinic_insurer
  belongs_to :clinic_insurance_plan, optional: true
end
