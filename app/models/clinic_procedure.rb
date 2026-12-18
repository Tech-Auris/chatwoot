# A procedure the unit performs (the Dashboard `procedimento`). The price is a state, never a
# sentinel: `amount` (base_price_cents, the private price unless the professional has their own),
# `on_request` ("sob consulta"), `free`, or `unset` (not answered). A procedure without a duration
# cannot be booked by the AI, so the screen shows it in red. `patient_guidance` reaches the AI.
class ClinicProcedure < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable
  include ErpLinkable

  PRICE_STATES = %w[amount on_request free unset].freeze

  auditable account: ->(procedure) { procedure.clinic_unit.account_id }, label: ->(procedure) { procedure.name }
  erp_link 'procedures', account: ->(procedure) { procedure.clinic_unit.account }

  belongs_to :clinic_unit
  belongs_to :category, class_name: 'ClinicProcedureCategory', foreign_key: :clinic_procedure_category_id, optional: true,
                        inverse_of: :procedures
  has_many :table_prices, class_name: 'ClinicProcedurePrice', dependent: :destroy, inverse_of: :clinic_procedure
  has_many :coverages, class_name: 'ClinicProcedureCoverage', dependent: :destroy, inverse_of: :clinic_procedure
  has_many :insurer_exclusions, class_name: 'ClinicInsurerProcedureExclusion', dependent: :destroy, inverse_of: :clinic_procedure

  validates :name, presence: true
  validates :tuss_code, format: { with: /\A\d{8}\z/ }, allow_blank: true
  validates :duration_minutes, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :price_state, inclusion: { in: PRICE_STATES }
  validates :base_price_cents, numericality: { only_integer: true, greater_than: 0 }, if: -> { price_state == 'amount' }
  validate :category_of_the_same_unit

  before_save -> { self.base_price_cents = nil unless price_state == 'amount' }

  scope :active, -> { where(active: true) }

  # Who performs it, as professional_unit ids: the professionals with an active price line for it;
  # nil (everyone in the unit) when nobody has one yet.
  def performer_link_ids
    ProfessionalPrice.active.where(clinic_procedure_id: id).distinct.pluck(:professional_unit_id).presence
  end

  private

  def category_of_the_same_unit
    errors.add(:clinic_procedure_category_id, :invalid) if category && category.clinic_unit_id != clinic_unit_id
  end
end
