require 'administrate/base_dashboard'

# Global catalog of the secretary AI tools (AiTool).
class AiToolDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    key: Field::String,
    name: Field::String,
    default_prompt: LongTextField,
    absence_phrase: LongTextField,
    active: Field::Boolean,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[id key name active].freeze
  FORM_ATTRIBUTES = %i[key name default_prompt absence_phrase active].freeze
  SHOW_PAGE_ATTRIBUTES = (FORM_ATTRIBUTES + %i[updated_at]).freeze

  def display_resource(tool)
    tool.name
  end
end
