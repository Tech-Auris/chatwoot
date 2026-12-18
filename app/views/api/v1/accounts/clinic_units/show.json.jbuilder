json.payload do
  json.partial! 'api/v1/models/clinic_unit', formats: [:json], resource: @unit
end
