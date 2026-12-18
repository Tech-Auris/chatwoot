json.payload do
  json.partial! 'api/v1/models/native_appointment', formats: [:json], resource: @appointment
end
json.idempotent_replay true if @idempotent_replay
