json.payload do
  if @profile
    json.extract! @profile, :assistant_name, :assistant_role, :objective, :scope, :restrictions, :writing_style,
                  :human_escalation, :languages
  end
  json.tools @tools do |tool|
    json.name tool.ai_tool.name
    json.enabled tool.enabled
  end
end
