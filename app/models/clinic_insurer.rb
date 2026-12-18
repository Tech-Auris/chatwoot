# An insurer (convênio) a unit takes, with its plans (the Dashboard `unidade_convenio`). The AI
# answers coverage in steps: does the unit take the insurer, then the plan. `plans_scope` says
# whether every plan is taken (`all`, minus the plans marked `excluded`) or only the plans listed
# (`listed`). It replaces the fake "Todos os planos X" plan of the Dashboard. Deactivating keeps
# it in the history and takes it out of the AI and the pickers. `card_min_digits`, `card_max_digits`
# and `card_validity_required` are the card rule checked on the patients' cards (PatientInsurance).
class ClinicInsurer < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable
  include ErpLinkable

  PLANS_SCOPES = %w[all listed].freeze
  PROCEDURES_SCOPES = %w[all listed].freeze

  auditable account: ->(insurer) { insurer.clinic_unit.account_id }, label: ->(insurer) { insurer.name }
  erp_link 'insurers', account: ->(insurer) { insurer.clinic_unit.account }

  belongs_to :clinic_unit
  has_many :plans, -> { order(:name) }, class_name: 'ClinicInsurancePlan', dependent: :destroy, inverse_of: :clinic_insurer
  has_many :patient_insurances, foreign_key: :insurer_id, dependent: :restrict_with_error, inverse_of: :insurer
  has_many :procedure_exclusions, class_name: 'ClinicInsurerProcedureExclusion', dependent: :destroy, inverse_of: :clinic_insurer

  accepts_nested_attributes_for :plans
  accepts_nested_attributes_for :procedure_exclusions, allow_destroy: true

  validates :name, presence: true
  validates :plans_scope, inclusion: { in: PLANS_SCOPES }
  validates :card_min_digits, :card_max_digits, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :procedures_scope, inclusion: { in: PROCEDURES_SCOPES }

  scope :active, -> { where(active: true) }

  # The unit-wide rule: every procedure of the unit except the exclusions.
  def covers_by_unit_rule?(procedure)
    procedures_scope == 'all' && procedure_exclusions.none? { |exclusion| exclusion.clinic_procedure_id == procedure.id }
  end
end
