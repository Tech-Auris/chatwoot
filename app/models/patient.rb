# The clinic's patient, migrated from the Supabase `patient` table and keeping its field names
# (full_name, info, "patient_id_ERP"), so the n8n flows read and write it with few changes.
# A patient can exist without a contact (registered at the front desk or by the ERP) until they
# show up on a channel; a contact holds at most one patient for now. The CPF is not unique,
# except on the Prontuário Auris (Padrão plan, `account.erp_enabled`): there it is unique per
# clinic and the patient gets a sequential record number, the medical record fields (sex, social
# name, address, alerts) and the insurance cards (PatientInsurance).
# `idioma` is the linked contact's language (Contact#language), read and written here as in Supabase.
class Patient < ApplicationRecord
  include Auditable
  auditable filtered: %i[cpf birth_date info social_name zip_code street address_number complement neighborhood city state alerts],
            label: ->(record) { record.display_name }

  # The Prontuário Auris fields, taken only on the Padrão plan.
  MEDICAL_RECORD_FIELDS = %w[sex social_name zip_code street address_number complement neighborhood city state alerts].freeze

  LANGUAGE_ALIASES = { 'portugues' => 'pt-br', 'portuguese' => 'pt-br', 'ingles' => 'en-us', 'english' => 'en-us',
                       'espanhol' => 'es-es', 'spanish' => 'es-es', 'frances' => 'fr-fr', 'french' => 'fr-fr' }.freeze

  belongs_to :account
  belongs_to :contact, optional: true
  # The electronic medical record is kept for 20 years: a patient with entries can't be deleted.
  has_many :clinical_records, dependent: :restrict_with_error
  # A patient with proposals can't be deleted either (merge them instead).
  has_many :quotes, dependent: :restrict_with_error
  # Nor one with receivables (Financeiro): nothing financial is deleted.
  has_many :clinic_invoices, dependent: :restrict_with_error
  has_many :insurances, -> { order(primary: :desc, id: :asc) }, class_name: 'PatientInsurance', dependent: :destroy, inverse_of: :patient

  enum :sex, { female: 0, male: 1, other: 2, not_informed: 3 }, prefix: true, validate: { allow_nil: true }

  attr_accessor :idioma

  before_validation :normalize_fields
  # A patient registered without a contact (front desk, ERP) needs a name; one created from a contact
  # can wait for it (the AI asks it instead of taking the WhatsApp profile name).
  validates :full_name, presence: true, unless: :contact_id?
  validates :phone_number, allow_blank: true, format: { with: /\A\+[1-9]\d{1,14}\z/ }
  validates :email, allow_blank: true, format: { with: Devise.email_regexp }
  validates :contact_id, uniqueness: { message: ->(*) { I18n.t('errors.patients.contact.taken') } }, allow_nil: true
  validate :cpf_checksum
  validate :contact_in_account
  validate :cpf_unique_in_erp_account, if: -> { account.erp_enabled? && cpf.present? }
  before_create :assign_record_number, if: -> { account.erp_enabled? }
  before_destroy :ensure_no_appointments, prepend: true, if: -> { account.erp_enabled? }
  after_save :apply_idioma
  after_commit :broadcast_change

  scope :ordered, -> { order(:full_name, :id) }
  # Patients whose name is only what the AI copied from the contact (the WhatsApp profile, the phone
  # or a placeholder) and that hold nothing the person gave: no CPF, birth date nor ERP id.
  scope :with_profile_name, lambda {
    joins(:contact).where(cpf: nil, birth_date: nil, patient_id_erp: nil)
                   .where('patients.full_name = contacts.name OR patients.full_name = patients.phone_number ' \
                          "OR patients.full_name = contacts.phone_number OR patients.full_name IN ('Paciente', 'Simulador')")
  }
  # Who has a birthday on `date`. Born on 29/02 counts on 28/02 when the year is not a leap year.
  scope :birthday_on, lambda { |date|
    days = date.month == 2 && date.day == 28 && !date.leap? ? [28, 29] : [date.day]
    where('EXTRACT(MONTH FROM patients.birth_date) = ? AND EXTRACT(DAY FROM patients.birth_date) IN (?)', date.month, days)
  }

  # "Português", "pt_BR", "en", "es-rs" → the catalog language id (by the language when the region
  # isn't in the catalog); nil when it doesn't map.
  def self.language_id_for(text, languages = Language.pluck(:code, :id).to_h)
    text = I18n.transliterate(text.to_s.strip.downcase).tr('_', '-')
    return if text.blank?

    language = text.split('-').first
    code = LANGUAGE_ALIASES[text] || languages.keys.find { |key| key == text } || languages.keys.find { |key| key.split('-').first == language }
    languages[code]
  end

  # Numbers the account's patients without one, in creation order, after the highest number in use.
  # Runs when the Prontuário Auris is turned on for the account.
  def self.assign_record_numbers!(account)
    with_record_number_lock(account.id) do
      start = account.patients.maximum(:record_number).to_i
      connection.exec_update(sanitize_sql([<<~SQL.squish, { start: start, account_id: account.id }]))
        UPDATE patients SET record_number = numbered.position + :start
        FROM (SELECT id, ROW_NUMBER() OVER (ORDER BY created_at, id) AS position FROM patients
              WHERE account_id = :account_id AND record_number IS NULL) numbered
        WHERE patients.id = numbered.id
      SQL
    end
  end

  # Serializes the record numbers (and CPF checks) of one account inside the current transaction.
  def self.with_record_number_lock(account_id, key = 'record_number', &)
    transaction do
      connection.execute(sanitize_sql(['SELECT pg_advisory_xact_lock(hashtext(?))', "patients:#{account_id}:#{key}"]))
      yield
    end
  end

  # Another patient of the account with the same CPF (the Padrão plan keeps it unique).
  def cpf_duplicate
    account.patients.where(cpf: cpf).where.not(id: id).order(:record_number, :id).first if cpf.present?
  end

  # The name the screens show: the patient's own, else the contact's (a patient the AI created waits
  # without a name until the person tells it), else the phone number.
  def display_name
    full_name.presence || contact&.name.presence || phone_number
  end

  # The appointments of the linked contact (an appointment belongs to the contact, see the Agenda).
  def appointments
    contact ? contact.appointments : Appointment.none
  end

  # The Supabase `patient` row, as the AI reads it.
  def webhook_data
    { id: id, contact_id: contact_id, full_name: full_name, phone_number: phone_number, 'e-mail': email, cpf: cpf,
      birth_date: birth_date&.iso8601, health_insurance: health_insurance, patient_id_ERP: patient_id_erp, info: info,
      idioma: contact&.language&.code }
  end

  private

  def normalize_fields
    self.full_name = full_name.to_s.squish.presence
    self.cpf = cpf.to_s.gsub(/\D/, '').presence
    self.email = email.to_s.strip.downcase.presence
    self.phone_number = phone_number.to_s.strip.presence
  end

  def apply_idioma
    language_id = contact && self.class.language_id_for(idioma)
    contact.update!(language_id: language_id) if language_id && contact.language_id != language_id
  end

  # Tells the open screens (contact, conversation panel, Prontuário) to reload the patient, so what
  # the AI writes through the API shows up at once. Only ids go out; the screens fetch the data.
  def broadcast_change
    contact_ids = [contact_id, *previous_changes['contact_id']].compact.uniq
    ActionCableBroadcastJob.perform_later(["account_#{account_id}"], 'patient.updated',
                                          { account_id: account_id, id: id, contact_ids: contact_ids })
  end

  def cpf_checksum
    errors.add(:cpf, I18n.t('errors.patients.cpf.invalid')) if cpf.present? && !BrDocumentChecksum.valid_cpf?(cpf)
  end

  # The advisory lock makes two saves of the same CPF wait for each other, so both can't pass.
  def cpf_unique_in_erp_account
    self.class.connection.execute(self.class.sanitize_sql(['SELECT pg_advisory_xact_lock(hashtext(?))', "patients:#{account_id}:cpf:#{cpf}"]))
    errors.add(:cpf, :taken) if cpf_duplicate
  end

  def assign_record_number
    self.class.with_record_number_lock(account_id) do
      self.record_number = account.patients.maximum(:record_number).to_i + 1
    end
  end

  def ensure_no_appointments
    return unless appointments.exists?

    errors.add(:base, I18n.t('errors.patients.has_appointments'))
    throw :abort
  end

  def contact_in_account
    errors.add(:contact_id, :invalid) if contact && contact.account_id != account_id
  end
end
