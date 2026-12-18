# One interval of the professional's weekly schedule in a unit (0 = Sunday … 6 = Saturday). A day
# may have several intervals (morning and afternoon), never overlapping.
class ProfessionalSchedule < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  auditable account: ->(schedule) { schedule.professional_unit.professional.account_id },
            label: ->(schedule) { schedule.professional_unit.professional.name }

  belongs_to :professional_unit

  validates :weekday, inclusion: { in: 0..6 }
  validates :starts_at, :ends_at, presence: true
  validate :ends_after_start
  validate :no_overlap

  private

  def ends_after_start
    errors.add(:ends_at, :invalid) if starts_at && ends_at && ends_at <= starts_at
  end

  def no_overlap
    return unless starts_at && ends_at

    overlapping = professional_unit.schedules.where(weekday: weekday).where.not(id: id)
                                   .where('starts_at < ? AND ends_at > ?', ends_at, starts_at)
    errors.add(:starts_at, :taken) if overlapping.exists?
  end
end
