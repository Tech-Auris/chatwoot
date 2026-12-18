json.payload do
  json.array! @insurances do |insurance|
    json.partial! 'api/v1/models/patient_insurance', formats: [:json], resource: insurance
  end
end
json.meta do
  json.insurers @insurers do |insurer|
    json.extract! insurer, :id, :name, :card_min_digits, :card_max_digits, :card_validity_required
    json.unit_name insurer.clinic_unit.name
    json.plans insurer.plans.select(&:active?), :id, :name
  end
end
