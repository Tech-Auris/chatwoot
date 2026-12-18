# What sets the unit apart, told to patients (Dashboard limits: 20 per unit, 250 characters).
class ClinicUnit::Differential < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable

  self.table_name = 'clinic_unit_differentials'

  CATEGORIES = %w[tradition reference team credibility experience specialization result other].freeze

  auditable account: ->(differential) { differential.clinic_unit.account_id }, label: ->(differential) { differential.clinic_unit.name }

  belongs_to :clinic_unit

  validates :category, inclusion: { in: CATEGORIES }
  validates :text, presence: true, length: { maximum: 250 }
end
