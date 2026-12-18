json.error @refusal.message
json.code @refusal.code.to_s
if @refusal.details.key?(:alternatives)
  json.alternatives @refusal.details[:alternatives]
end
if @refusal.details[:appointment]
  json.appointment do
    json.partial! 'api/v1/models/native_appointment', formats: [:json], resource: @refusal.details[:appointment]
  end
end
