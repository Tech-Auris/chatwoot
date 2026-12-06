json.type 'patient'
json.merge! resource.webhook_data
json.created_at resource.created_at.to_i
json.updated_at resource.updated_at.to_i
