json.type 'patient'
json.merge! resource.webhook_data
json.display_name resource.display_name
json.record_number resource.record_number
json.extract! resource, *Patient::MEDICAL_RECORD_FIELDS
json.created_at resource.created_at.to_i
json.updated_at resource.updated_at.to_i
if resource.contact
  json.contact do
    json.type 'contact'
    json.id resource.contact.id
    json.name resource.contact.name
    json.phone_number resource.contact.phone_number
    json.thumbnail resource.contact.avatar_url
    json.last_activity_at resource.contact.last_activity_at&.to_i
  end
end
