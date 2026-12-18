# A plan of an insurer (the Dashboard `unidade_plano`). `excluded` + `exclusion_reason` is the
# structured "todos, exceto…": the AI answers "não" with the reason instead of reading free text.
class ClinicInsurancePlan < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable
  include ErpLinkable

  auditable account: ->(plan) { plan.clinic_insurer.clinic_unit.account_id }, label: ->(plan) { "#{plan.clinic_insurer.name} · #{plan.name}" }
  erp_link 'plans', account: ->(plan) { plan.clinic_insurer.clinic_unit.account }, scope: ->(plan) { plan.clinic_insurer.integration_code }

  belongs_to :clinic_insurer

  validates :name, presence: true
  validates :exclusion_reason, presence: true, if: :excluded?

  scope :active, -> { where(active: true) }
end
