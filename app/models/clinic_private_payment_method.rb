# How a private (particular) patient can pay at the unit, with a note the AI reads
# ("até 6x sem juros"). The Dashboard kept them without a screen.
class ClinicPrivatePaymentMethod < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  PAYMENT_METHODS = %w[pix card card_installments cash].freeze

  auditable account: ->(method) { method.clinic_unit.account_id }, label: ->(method) { method.payment_method }

  belongs_to :clinic_unit

  validates :payment_method, inclusion: { in: PAYMENT_METHODS }, uniqueness: { scope: :clinic_unit_id }

  scope :active, -> { where(active: true) }
end
