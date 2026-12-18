# A private price table of the unit (padrão, à vista, social). The prices themselves hang on the
# procedures and professionals; this is the list the clinic picks from.
class ClinicPriceTable < ApplicationRecord
  include Auditable

  # The standard private table every unit has (the guided setup creates it); the others are extras.
  DEFAULT_NAME = 'Particular'.freeze

  auditable account: ->(table) { table.clinic_unit.account_id }, label: ->(table) { table.name }

  belongs_to :clinic_unit

  validates :name, presence: true, uniqueness: { scope: :clinic_unit_id }

  scope :active, -> { where(active: true) }
  scope :extra, -> { where.not('lower(clinic_price_tables.name) = ?', DEFAULT_NAME.downcase) }
end
