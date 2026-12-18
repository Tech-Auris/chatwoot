json.payload do
  json.clinic do
    json.name Current.account.name
    json.email Current.account.email_contact
    json.responsible Current.account.name_owner
    json.whatsapp Current.account.phone_contact
  end
  json.onboarding_completed_at Current.account.clinic_onboarding_completed_at&.to_i
  json.plan do
    json.units Clinic::Readiness.plan_limit(Current.account, 'clinic_units')
    json.professionals Clinic::Readiness.plan_limit(Current.account, 'professionals')
  end
  json.units @units do |unit|
    json.partial! 'api/v1/models/clinic_unit', formats: [:json], resource: unit
  end
  json.counts @counts
end
