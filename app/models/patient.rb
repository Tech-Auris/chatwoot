# The clinic's patient, migrated from the Supabase `patient` table and keeping its field names
# (full_name, info, "patient_id_ERP"), so the n8n flows read and write it with few changes.
# A patient can exist without a contact (registered at the front desk or by the ERP) until they
# show up on a channel; a contact holds at most one patient for now. The CPF is not unique.
# `idioma` is the linked contact's language (Contact#language), read and written here as in Supabase.
class Patient < ApplicationRecord
  include Auditable
  auditable filtered: %i[cpf birth_date info], label: ->(record) { record.full_name }

  LANGUAGE_ALIASES = { 'portugues' => 'pt-br', 'portuguese' => 'pt-br', 'ingles' => 'en-us', 'english' => 'en-us',
                       'espanhol' => 'es-es', 'spanish' => 'es-es', 'frances' => 'fr-fr', 'french' => 'fr-fr' }.freeze

  belongs_to :account
  belongs_to :contact, optional: true

  attr_accessor :idioma

  before_validation :normalize_fields
  validates :full_name, presence: true
  validates :phone_number, allow_blank: true, format: { with: /\A\+[1-9]\d{1,14}\z/ }
  validates :email, allow_blank: true, format: { with: Devise.email_regexp }
  validates :contact_id, uniqueness: { message: ->(*) { I18n.t('errors.patients.contact.taken') } }, allow_nil: true
  validate :cpf_checksum
  validate :contact_in_account
  after_save :apply_idioma
  after_commit :broadcast_change

  scope :ordered, -> { order(:full_name, :id) }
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

  # The Supabase `patient` row, as the AI reads it.
  def webhook_data
    { id: id, contact_id: contact_id, full_name: full_name, phone_number: phone_number, 'e-mail': email, cpf: cpf,
      birth_date: birth_date&.iso8601, health_insurance: health_insurance, patient_id_ERP: patient_id_erp, info: info,
      idioma: contact&.language&.code }
  end

  private

  def normalize_fields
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

  def contact_in_account
    errors.add(:contact_id, :invalid) if contact && contact.account_id != account_id
  end
end
