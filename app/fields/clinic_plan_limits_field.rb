require 'administrate/field/base'

# "Clinic plan limits" in Super Admin › Accounts: how many units and professionals the clinic's plan
# contracts. They live in `accounts.limits` (`clinic_units`, `professionals`; blank = 1) and set the
# unit slots of the guided setup and the "Uso do plano" of the clinic overview. Saved by
# `SuperAdmin::AccountsController#merge_clinic_plan_limits`.
class ClinicPlanLimitsField < Administrate::Field::Base
  LIMITS = { clinic_units: 'Units', professionals: 'Professionals' }.freeze

  def to_s
    'Clinic plan limits'
  end

  def options
    LIMITS.map { |key, label| { key: key, label: label, value: data[key.to_s] } }
  end
end
