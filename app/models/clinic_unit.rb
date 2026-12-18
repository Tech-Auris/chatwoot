# A unit (address) of the clinic, with what the secretary AI tells patients about it: contact,
# scope, infrastructure, differentials, booking policies and business hours. It replaces the
# Dashboard's "Dados Gerais da Unidade" and "Horários de Funcionamento" pages, so the limits are
# the Dashboard's. Edited in Configurações › Clínica once the account is migrated
# (`internal_onboarding_migrated`), on every plan.
#
# A blank critical field is never an answer: `nil` minutes mean "não informado", and each rule
# list has a state (`rules`, `none` = "the clinic has no such policy", `unset` = not filled in).
class ClinicUnit < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable
  include Clinic::SearchIndexable
  include ErpLinkable

  auditable account: :account_id, label: ->(unit) { unit.name }
  erp_link 'units', account: :account.to_proc

  POLICY_STATES = %w[rules none unset].freeze
  # listed = only the insurers registered; all = any insurer; none = private only.
  INSURANCE_ACCEPTANCES = %w[listed all none unset].freeze
  POLICY_STATE_FIELDS = %i[not_performed_state rescheduling_policy_state cancellation_policy_state no_show_policy_state].freeze
  REQUIRED_BOOKING_FIELDS = %w[full_name cpf birth_date zip_code email rg insurance_card address].freeze
  INFRASTRUCTURE_ITEMS = %w[free_parking paid_parking accessibility waiting_room wifi breakfast kids_area usb_chargers pet_friendly].freeze
  MINUTE_FIELDS = %i[arrival_advance_minutes late_tolerance_minutes].freeze
  LIST_LIMITS = {
    references: 3, custom_booking_fields: 10, critical_rules: 10, specific_rules: 10, rescheduling_rules: 10,
    cancellation_rules: 10, no_show_rules: 10, patient_guidance: 10
  }.freeze
  MAX_DIFFERENTIALS = 20

  belongs_to :account
  has_many :differentials, -> { order(:position, :id) }, class_name: 'ClinicUnit::Differential', dependent: :destroy, inverse_of: :clinic_unit
  has_many :business_hours, -> { order(:weekday) }, class_name: 'ClinicUnit::BusinessHour', dependent: :destroy, inverse_of: :clinic_unit
  has_many :insurers, -> { order(:name) }, class_name: 'ClinicInsurer', dependent: :destroy, inverse_of: :clinic_unit
  has_many :private_payment_methods, class_name: 'ClinicPrivatePaymentMethod', dependent: :destroy, inverse_of: :clinic_unit
  has_many :price_tables, -> { order(:name) }, class_name: 'ClinicPriceTable', dependent: :destroy, inverse_of: :clinic_unit
  has_many :procedure_categories, class_name: 'ClinicProcedureCategory', dependent: :destroy, inverse_of: :clinic_unit
  has_many :procedures, -> { order(:name) }, class_name: 'ClinicProcedure', dependent: :destroy, inverse_of: :clinic_unit
  has_many :professional_units, dependent: :destroy

  scope :active, -> { where(active: true) }

  validates :name, presence: true
  validates :state, length: { is: 2 }, allow_blank: true
  validates :zip_code, format: { with: /\A\d{8}\z/ }, allow_blank: true
  validates(*MINUTE_FIELDS, numericality: { only_integer: true, in: 0..60 }, allow_nil: true)
  validates :min_booking_notice_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates(*POLICY_STATE_FIELDS, inclusion: { in: POLICY_STATES })
  validates :insurance_acceptance, inclusion: { in: INSURANCE_ACCEPTANCES }
  validate :minutes_in_steps_of_five
  validate :list_limits
  validate :known_booking_fields
  validate :known_infrastructure

  # The automatic part of the unit's scope: categories with an active procedure.
  def scope_categories
    procedure_categories.active.joins(:procedures).merge(ClinicProcedure.active).distinct.includes(:kind).map(&:display_name).sort
  end

  # Replaces the differentials with the given list, keeping its order.
  def replace_differentials!(items)
    items = Array(items)
    if items.size > MAX_DIFFERENTIALS
      errors.add(:differentials, :too_long, count: MAX_DIFFERENTIALS)
      raise ActiveRecord::RecordInvalid, self
    end

    transaction do
      differentials.destroy_all
      items.each_with_index { |item, index| differentials.create!(category: item[:category], text: item[:text], position: index) }
    end
  end

  # Upserts one row per weekday given (0 = Sunday … 6 = Saturday).
  def save_business_hours!(items)
    transaction do
      Array(items).each do |item|
        hour = business_hours.find_or_initialize_by(weekday: item[:weekday])
        hour.update!(item.slice(:active, :opens_at, :closes_at, :note))
      end
    end
  end

  private

  def minutes_in_steps_of_five
    MINUTE_FIELDS.each do |field|
      value = public_send(field)
      errors.add(field, :invalid) if value.is_a?(Integer) && (value % 5).nonzero?
    end
  end

  def list_limits
    LIST_LIMITS.each do |field, limit|
      errors.add(field, :too_long, count: limit) if public_send(field).size > limit
    end
  end

  def known_booking_fields
    errors.add(:required_booking_fields, :inclusion) unless (required_booking_fields - REQUIRED_BOOKING_FIELDS).empty?
  end

  def known_infrastructure
    errors.add(:infrastructure, :inclusion) unless (infrastructure.keys - INFRASTRUCTURE_ITEMS).empty?
  end
end
