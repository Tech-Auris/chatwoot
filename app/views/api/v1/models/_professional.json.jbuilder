json.extract! resource, :id, :prefix, :name, :integration_code, :integration_name, :council, :council_number, :council_uf, :rqe, :age_scope, :min_age,
              :max_age, :age_note, :education, :differentials, :experiences, :symptoms, :conditions, :when_to_seek, :instagram_url,
              :private_payment_note, :absence_reason, :absence_note, :color, :active
json.specialties resource.specialties.map(&:name).sort
# The professional's login (Acesso tab): none (Sem login), invited (Convite enviado) or active (Com login).
json.access do
  json.status resource.login_status
  json.email resource.user&.email
  json.sees_all_medical_records resource.sees_all_medical_records
end
json.units resource.professional_units do |link|
  json.clinic_unit_id link.clinic_unit_id
  json.insurers_scope link.insurers_scope
  json.schedules link.schedules do |schedule|
    json.weekday schedule.weekday
    json.starts_at schedule.starts_at.strftime('%H:%M')
    json.ends_at schedule.ends_at.strftime('%H:%M')
    json.note schedule.note
  end
  json.insurers link.insurer_rules, :clinic_insurer_id, :excluded, :exclusion_reason
end
