require 'administrate/base_dashboard'

# A catalog tool turned on or off for one clinic (AccountAiTool).
class AccountAiToolDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    account: Field::BelongsTo.with_options(searchable: true, searchable_fields: ['name']),
    ai_tool: Field::BelongsTo,
    enabled: Field::Boolean,
    prompt_override: LongTextField,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[id account ai_tool enabled].freeze
  FORM_ATTRIBUTES = %i[account ai_tool enabled prompt_override].freeze
  SHOW_PAGE_ATTRIBUTES = (FORM_ATTRIBUTES + %i[updated_at]).freeze

  def display_resource(tool)
    "#{tool.account&.name} · #{tool.ai_tool&.name}"
  end
end
