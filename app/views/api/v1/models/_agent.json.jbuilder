json.id resource.id
# could be nil for a deleted agent hence the safe operator before account id
json.account_id Current.account&.id
json.availability_status resource.availability_status
json.auto_offline resource.auto_offline
json.confirmed resource.confirmed?
json.email resource.email
json.provider resource.provider
json.available_name resource.available_name
json.custom_attributes resource.custom_attributes if resource.custom_attributes.present?
json.name resource.name
json.role resource.role
json.is_ai_user resource.id == Conversation.ai_user_id
json.thumbnail resource.avatar_url
# When they joined this account ("New" in the Clínica virtual people list).
json.joined_at resource.current_account_user&.created_at&.to_i
json.custom_role_id resource.current_account_user&.custom_role_id if ChatwootApp.enterprise?
# The job in the clinic ("Recepção"), next to the name in the Auris Agents Equipe list.
json.title resource.current_account_user&.title
json.access_profile_id resource.current_account_user&.access_profile_id
json.access_profile_name resource.current_account_user&.access_profile&.name
