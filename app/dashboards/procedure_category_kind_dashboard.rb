require 'administrate/base_dashboard'

# Global catalog of procedure category types (ProcedureCategoryKind).
class ProcedureCategoryKindDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    key: Field::String,
    name: Field::String,
    active: Field::Boolean,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[id key name active].freeze
  FORM_ATTRIBUTES = %i[key name active].freeze
  SHOW_PAGE_ATTRIBUTES = (FORM_ATTRIBUTES + %i[updated_at]).freeze

  def display_resource(kind)
    kind.name
  end
end
