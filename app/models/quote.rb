# A clinic's proposal (orçamento) for a patient, Padrão plan only: procedures with a snapshot of
# their name and price, a discount (% or R$), a validity and a payment condition (1 to 12
# installments and a suggested method). Numbered per clinic (P-0001…).
#
# Status: draft → sent → viewed → approved / rejected / awaiting_financing → executed; a proposal
# not approved by its validity becomes expired (Quotes::ExpireJob) and its link no longer approves.
# The patient opens it at /q/:token after confirming the last 4 digits of their phone.
# Every step lands in QuoteEvent (who and when); changes also go to the activity log.
class Quote < ApplicationRecord
  include Auditable

  auditable only: %i[status valid_until discount_kind discount_percent total_cents installments_count suggested_method notes],
            label: ->(quote) { quote.display_number }

  DISCOUNT_KINDS = %w[amount percent].freeze
  PAYMENT_METHODS = %w[pix card boleto cash].freeze
  MAX_INSTALLMENTS = 12
  DEFAULT_VALIDITY = 15.days
  EDITABLE_STATUSES = %w[draft sent viewed awaiting_financing].freeze
  OPEN_STATUSES = %w[sent viewed awaiting_financing].freeze
  # The statuses each one may be reached from.
  TRANSITIONS = {
    'sent' => %w[draft sent viewed],
    'viewed' => %w[sent],
    'approved' => %w[draft sent viewed awaiting_financing],
    'rejected' => %w[draft sent viewed awaiting_financing],
    'awaiting_financing' => %w[sent viewed],
    'executed' => %w[approved],
    'expired' => OPEN_STATUSES
  }.freeze

  class InvalidTransition < StandardError; end

  belongs_to :account
  belongs_to :clinic_unit
  belongs_to :patient
  belongs_to :conversation, optional: true
  belongs_to :professional, optional: true
  belongs_to :approved_by, class_name: 'User', optional: true
  has_many :items, -> { order(:id) }, class_name: 'QuoteItem', dependent: :destroy, inverse_of: :quote
  has_many :events, -> { order(:created_at, :id) }, class_name: 'QuoteEvent', dependent: :delete_all, inverse_of: :quote

  enum :status, { draft: 0, sent: 1, viewed: 2, approved: 3, rejected: 4, awaiting_financing: 5, executed: 6, expired: 7 }
  enum :approved_via, { patient_link: 0, staff: 1 }, prefix: true

  accepts_nested_attributes_for :items, allow_destroy: true

  validates :valid_until, presence: true
  validates :discount_kind, inclusion: { in: DISCOUNT_KINDS }
  validates :discount_percent, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }, allow_nil: true
  validates :installments_count, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: MAX_INSTALLMENTS }
  validates :suggested_method, inclusion: { in: PAYMENT_METHODS }, allow_nil: true
  validate :records_of_the_account

  before_validation :apply_defaults, on: :create
  before_validation :compute_totals
  before_create :assign_number

  scope :expirable, -> { where(status: OPEN_STATUSES).where(valid_until: ...Date.current) }

  def display_number
    format('P-%04d', number.to_i)
  end

  def editable?
    EDITABLE_STATUSES.include?(status)
  end

  def valid_on?(date = Date.current)
    valid_until >= date
  end

  # The patient may approve while the proposal is out with them and still valid.
  def approvable_by_patient?
    OPEN_STATUSES.include?(status) && valid_on?
  end

  # The phone that unlocks the public page: the patient's, else their contact's.
  def phone_number
    patient.phone_number.presence || patient.contact&.phone_number
  end

  def phone_last4
    phone_number.to_s.gsub(/\D/, '').last(4)
  end

  def verify_phone(last4)
    phone_last4.length == 4 && ActiveSupport::SecurityUtils.secure_compare(phone_last4, last4.to_s.gsub(/\D/, ''))
  end

  def public_url
    "#{ENV.fetch('FRONTEND_URL', '')}/q/#{public_token}"
  end

  def calculation
    Quotes::CalculatorService.new(
      items: items.reject(&:marked_for_destruction?).map { |item| { quantity: item.quantity, unit_amount_cents: item.unit_amount_cents } },
      discount_kind: discount_kind, discount_percent: discount_percent, discount_cents: discount_cents, installments_count: installments_count
    ).perform
  end

  def can_transition_to?(new_status)
    TRANSITIONS.fetch(new_status.to_s).include?(status)
  end

  # Moves to `new_status` (with the extra attributes) and records the event, in one transaction.
  def transition!(new_status, actor: nil, event: new_status.to_s, metadata: {}, **attributes)
    raise InvalidTransition, I18n.t('errors.quotes.invalid_transition') unless can_transition_to?(new_status)

    transaction do
      update!(status: new_status, **attributes)
      log_event(event, actor: actor, metadata: metadata)
    end
  end

  def log_event(event, actor: nil, metadata: {})
    events.create!(event: event, actor: actor, metadata: metadata)
  end

  private

  def apply_defaults
    self.valid_until ||= Date.current + DEFAULT_VALIDITY
    self.public_token ||= SecureRandom.urlsafe_base64(24)
  end

  def compute_totals
    items.each(&:compute_total)
    result = calculation
    self.subtotal_cents = result.subtotal_cents
    self.discount_cents = result.discount_cents
    self.total_cents = result.total_cents
  end

  # Serialized per account, so two proposals saved at once never share a number.
  def assign_number
    self.class.transaction do
      self.class.connection.execute(self.class.sanitize_sql(['SELECT pg_advisory_xact_lock(hashtext(?))', "quotes:#{account_id}:number"]))
      self.number = account.quotes.maximum(:number).to_i + 1
    end
  end

  def records_of_the_account
    %i[patient clinic_unit conversation professional].each do |association|
      record = public_send(association)
      errors.add(:"#{association}_id", :invalid) if record && record.account_id != account_id
    end
    errors.add(:items, :blank) if items.reject(&:marked_for_destruction?).empty?
  end
end
