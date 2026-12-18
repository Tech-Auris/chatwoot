json.payload do
  json.partial! 'api/v1/models/patient_insurance', formats: [:json], resource: @insurance
end
