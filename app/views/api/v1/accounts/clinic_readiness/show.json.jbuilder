json.payload do
  json.merge! @readiness
  json.onboarding_completed Current.account.clinic_onboarding_completed_at.present?
  json.languages @profile&.languages || []
  json.tools @tools do |tool|
    json.key tool.ai_tool.key
    json.name tool.ai_tool.name
  end
  # The Auris team (Super Admin, imports, jobs) shows as "Time Auris": no actor name.
  json.recent_changes @recent_changes do |log|
    json.id log.id
    json.action log.action
    json.auditable_type log.auditable_type
    json.auditable_label log.auditable_label
    json.actor_name log.actor_type == 'User' ? log.actor_label : nil
    json.created_at log.created_at.to_i
  end
end
