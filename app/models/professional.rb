# A professional of the clinic, one profile per person even when they work in several units (the
# Dashboard keeps one row per unit; the migration joins them). Weekly schedule, insurers and prices
# are per unit (ProfessionalUnit). The age range is explicit: `all`, `range` (min_age..max_age) or
# `unset`; when unset the AI says nothing about age and hands over to the team.
class Professional < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable
  include ErpLinkable

  PREFIXES = %w[dr dra prof enfa enf fisio fono nutr psic].freeze
  AGE_SCOPES = %w[all range unset].freeze
  LIST_LIMITS = { education: 6, differentials: 10, experiences: 5 }.freeze
  MAX_SPECIALTIES = 5

  auditable account: :account_id, label: ->(professional) { professional.name }
  erp_link 'professionals', account: :account.to_proc

  belongs_to :account
  belongs_to :user, optional: true
  has_many :professional_specialties, dependent: :destroy
  has_many :specialties, through: :professional_specialties
  has_many :professional_units, dependent: :destroy
  has_many :clinic_units, through: :professional_units

  validates :name, presence: true
  validates :prefix, inclusion: { in: PREFIXES }, allow_blank: true
  validates :age_scope, inclusion: { in: AGE_SCOPES }
  validates :min_age, :max_age, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :age_range, if: -> { age_scope == 'range' }
  validate :list_limits
  validate :specialty_limit

  scope :active, -> { where(active: true) }

  # Takes names, reusing the account's specialties case-insensitively ("dermatologia" = "Dermatologia").
  def specialty_names=(names)
    self.specialties = Array(names).map(&:strip).compact_blank.uniq(&:downcase).map do |name|
      account.specialties.where('lower(name) = ?', name.downcase).first || account.specialties.new(name: name)
    end
  end

  # The patients whose electronic medical record this professional reads: the ones they saw (an
  # appointment with them) or wrote in, or every patient when the clinic allows it
  # (`sees_all_medical_records`, set by an administrator on the Acesso tab).
  def medical_record_patients
    return account.patients if sees_all_medical_records?

    account.patients.where(contact_id: account.appointments.where(professional_id: id).select(:contact_id))
           .or(account.patients.where(id: account.clinical_records.where(professional_id: id).select(:patient_id)))
  end

  # The professional login: `none`, `invited` (the e-mail to create the password was not used yet) or `active`.
  def login_status
    return 'none' if user.nil?

    user.confirmed? ? 'active' : 'invited'
  end

  private

  def age_range
    errors.add(:min_age, :blank) if min_age.nil? && max_age.nil?
    errors.add(:max_age, :invalid) if min_age && max_age && max_age < min_age
  end

  def list_limits
    LIST_LIMITS.each { |field, limit| errors.add(field, :too_long, count: limit) if public_send(field).size > limit }
  end

  def specialty_limit
    errors.add(:specialties, :too_long, count: MAX_SPECIALTIES) if specialties.size > MAX_SPECIALTIES
  end
end
