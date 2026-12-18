# When the unit is open on a weekday (0 = Sunday … 6 = Saturday). An active day needs both times.
class ClinicUnit::BusinessHour < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  self.table_name = 'clinic_unit_business_hours'

  auditable account: ->(hour) { hour.clinic_unit.account_id }, label: ->(hour) { hour.clinic_unit.name }

  belongs_to :clinic_unit

  validates :weekday, inclusion: { in: 0..6 }, uniqueness: { scope: :clinic_unit_id }
  validates :opens_at, :closes_at, presence: true, if: :active?
  validate :closes_after_opening, if: -> { opens_at && closes_at }

  private

  def closes_after_opening
    errors.add(:closes_at, :invalid) unless closes_at > opens_at
  end
end
