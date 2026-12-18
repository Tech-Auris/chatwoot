json.payload @appointments do |appointment|
  json.partial! 'api/v1/models/native_appointment', formats: [:json], resource: appointment
end
