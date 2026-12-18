# A procedure category of the unit (the Dashboard `procedimento_categoria`), pointing at a global
# type. `name` is only for the "Personalizada" type; otherwise the type's name is shown. Categories
# with an active procedure make up the unit's automatic scope.
class ClinicProcedureCategory < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  auditable account: ->(category) { category.clinic_unit.account_id }, label: ->(category) { category.display_name }

  belongs_to :clinic_unit
  belongs_to :kind, class_name: 'ProcedureCategoryKind', foreign_key: :procedure_category_kind_id, inverse_of: :clinic_procedure_categories
  has_many :procedures, class_name: 'ClinicProcedure', dependent: :restrict_with_error, inverse_of: :category

  scope :active, -> { where(active: true) }

  def display_name
    name.presence || kind.name
  end
end
