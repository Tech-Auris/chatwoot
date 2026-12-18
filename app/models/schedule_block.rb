# A period nobody books in the Agenda (Padrão plan): a professional's vacation or meeting, or,
# without a professional, the whole unit (a holiday). A professional's block holds in every unit.
class ScheduleBlock < ApplicationRecord
  include Auditable

  auditable account: :account_id, label: ->(block) { block.reason.presence || block.clinic_unit.name }

  belongs_to :account
  belongs_to :clinic_unit
  belongs_to :professional, optional: true
  belongs_to :created_by, class_name: 'User', optional: true

  validates :starts_at, :ends_at, presence: true
  validates :reason, length: { maximum: 255 }
  validate :ends_after_start
  validate :records_of_the_account

  # Blocks overlapping [starts_at, ends_at) that hold for the professional in the unit.
  scope :overlapping, ->(starts_at, ends_at) { where('starts_at < ? AND ends_at > ?', ends_at, starts_at) }
  scope :holding_for, lambda { |professional_id, clinic_unit_id|
    where(professional_id: professional_id).or(where(professional_id: nil, clinic_unit_id: clinic_unit_id))
  }

  private

  def ends_after_start
    errors.add(:ends_at, :invalid) if starts_at && ends_at && ends_at <= starts_at
  end

  def records_of_the_account
    errors.add(:clinic_unit_id, :invalid) if clinic_unit && clinic_unit.account_id != account_id
    errors.add(:professional_id, :invalid) if professional && professional.account_id != account_id
  end
end
