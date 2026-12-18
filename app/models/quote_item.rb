# A line of a clinic proposal (Quote). Name and unit price are a snapshot taken when the line is
# written: changing the procedure or its price later does not change the proposal.
class QuoteItem < ApplicationRecord
  belongs_to :quote
  belongs_to :clinic_procedure, optional: true

  validates :name, presence: true
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :unit_amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :procedure_of_the_unit

  before_validation :snapshot_name

  def compute_total
    self.total_cents = quantity.to_i * unit_amount_cents.to_i
  end

  private

  def snapshot_name
    self.name = clinic_procedure.name if name.blank? && clinic_procedure
  end

  def procedure_of_the_unit
    errors.add(:clinic_procedure_id, :invalid) if clinic_procedure && clinic_procedure.clinic_unit_id != quote&.clinic_unit_id
  end
end
