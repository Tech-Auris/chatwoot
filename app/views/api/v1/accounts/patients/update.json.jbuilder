json.payload do
  json.partial! 'api/v1/models/patient', formats: [:json], resource: @patient
end
