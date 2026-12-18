require 'administrate/base_dashboard'

# The clinic's AI assistant (AccountAiProfile), edited only by the Auris team.
class AccountAiProfileDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    account: Field::BelongsTo.with_options(searchable: true, searchable_fields: ['name']),
    assistant_name: Field::String,
    assistant_role: Field::String,
    objective: LongTextField,
    scope: LongTextField,
    restrictions_text: LongTextField,
    writing_style: LongTextField,
    human_escalation: LongTextField,
    languages_text: Field::String,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[id account assistant_name assistant_role].freeze

  FORM_ATTRIBUTES = %i[
    account assistant_name assistant_role objective scope restrictions_text writing_style human_escalation languages_text
  ].freeze

  SHOW_PAGE_ATTRIBUTES = (FORM_ATTRIBUTES + %i[updated_at]).freeze

  def display_resource(profile)
    "#{profile.account&.name} · #{profile.assistant_name.presence || 'AI assistant'}"
  end
end
