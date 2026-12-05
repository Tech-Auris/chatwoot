json.type 'contact'
json.additional_attributes resource.additional_attributes
json.availability_status resource.availability_status
json.email resource.email
json.id resource.id
json.name resource.name
json.phone_number resource.phone_number
json.blocked resource.blocked
json.marketing_opt_out resource.marketing_opt_out
json.marketing_opt_out_at resource.marketing_opt_out_at&.to_i
json.marketing_opt_out_source resource.marketing_opt_out_source
json.ai_disabled resource.ai_disabled
json.ai_disabled_at resource.ai_disabled_at&.to_i
json.ai_disabled_by_name resource.ai_disabled_by&.name
json.identifier resource.identifier
json.company_id resource.company_id if Current.account&.feature_enabled?('companies')
json.thumbnail resource.avatar_url
json.custom_attributes resource.custom_attributes
json.labels resource.label_list
json.last_activity_at resource.last_activity_at.to_i if resource[:last_activity_at].present?
json.created_at resource.created_at.to_i if resource[:created_at].present?
json.group_type resource.group_type
json.account_id resource.account_id
json.language_id resource.language_id
json.language_code resource.language&.code
json.merge! resource.patient_data
# we only want to output contact inbox when its /contacts endpoints
if defined?(with_contact_inboxes) && with_contact_inboxes.present?
  json.contact_inboxes do
    json.array! resource.contact_inboxes do |contact_inbox|
      json.partial! 'api/v1/models/contact_inbox', formats: [:json], resource: contact_inbox
    end
  end
end
