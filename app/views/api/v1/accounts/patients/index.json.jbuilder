json.meta do
  json.count @count
  json.current_page @current_page
  json.health_insurances @health_insurances
end
json.payload do
  json.array! @patients do |patient|
    json.partial! 'api/v1/models/patient', formats: [:json], resource: patient
  end
end
