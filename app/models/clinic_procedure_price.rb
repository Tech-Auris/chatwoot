# The price of a procedure in one of the unit's extra price tables (tabela social, cartão…). No row
# means the table follows the private price; `active: false` means the table does not apply to the
# procedure (the professionals don't inherit it).
class ClinicProcedurePrice < ApplicationRecord
  PRICE_STATES = %w[amount on_request].freeze

  belongs_to :clinic_procedure
  belongs_to :clinic_price_table

  validates :price_state, inclusion: { in: PRICE_STATES }
  validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }, if: -> { price_state == 'amount' }
  validates :clinic_price_table_id, uniqueness: { scope: :clinic_procedure_id }

  before_save -> { self.amount_cents = nil unless price_state == 'amount' }
end
