json.payload @professionals do |professional|
  json.partial! 'api/v1/models/professional', formats: [:json], resource: professional
end
json.specialties @specialties
