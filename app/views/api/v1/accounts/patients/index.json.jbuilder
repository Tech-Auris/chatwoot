json.payload do
  json.array! @patients do |patient|
    json.partial! 'api/v1/models/patient', formats: [:json], resource: patient
  end
end
