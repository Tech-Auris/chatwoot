json.payload do
  json.partial! 'api/v1/models/professional', formats: [:json], resource: @professional
end
