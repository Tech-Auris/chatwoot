# A professional working in a unit: their weekly schedule, the insurers they take there and their
# prices (PPCP). `insurers_scope` = `all` (every insurer the unit takes, minus the excluded ones) or
# `listed` (only the listed ones). This reaches the AI even without a price row.
class ProfessionalUnit < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  INSURERS_SCOPES = %w[all listed].freeze

  auditable account: ->(link) { link.professional.account_id }, label: ->(link) { "#{link.professional.name} · #{link.clinic_unit.name}" }

  belongs_to :professional
  belongs_to :clinic_unit
  has_many :insurer_rules, class_name: 'ProfessionalUnitInsurer', dependent: :destroy, inverse_of: :professional_unit
  has_many :schedules, -> { order(:weekday, :starts_at) }, class_name: 'ProfessionalSchedule', dependent: :destroy, inverse_of: :professional_unit
  has_many :prices, class_name: 'ProfessionalPrice', dependent: :destroy, inverse_of: :professional_unit

  validates :insurers_scope, inclusion: { in: INSURERS_SCOPES }
  validates :clinic_unit_id, uniqueness: { scope: :professional_id }
  validate :unit_of_the_same_account

  def accepts?(insurer)
    return false unless unit_takes?(insurer)

    rule = insurer_rules.find { |item| item.clinic_insurer_id == insurer.id }
    return false if rule&.excluded?

    insurers_scope == 'all' || rule.present?
  end

  # Replaces the schedule with the given intervals ({ weekday, starts_at, ends_at, note }).
  def replace_schedules!(items)
    transaction do
      schedules.destroy_all
      Array(items).each { |item| schedules.create!(item.to_h.symbolize_keys.slice(:weekday, :starts_at, :ends_at, :note)) }
    end
  end

  # Replaces the insurer rules ({ clinic_insurer_id, excluded, exclusion_reason }).
  def replace_insurer_rules!(items)
    transaction do
      insurer_rules.destroy_all
      Array(items).each do |item|
        insurer_rules.create!(item.to_h.symbolize_keys.slice(:clinic_insurer_id, :excluded, :exclusion_reason))
      end
    end
  end

  private

  def unit_takes?(insurer)
    insurer.active? && insurer.clinic_unit_id == clinic_unit_id && clinic_unit.insurance_acceptance != 'none'
  end

  def unit_of_the_same_account
    errors.add(:clinic_unit_id, :invalid) if clinic_unit && professional && clinic_unit.account_id != professional.account_id
  end
end
