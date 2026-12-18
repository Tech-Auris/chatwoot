json.payload @insurers do |insurer|
  json.partial! 'api/v1/models/clinic_insurer', formats: [:json], resource: insurer
end
