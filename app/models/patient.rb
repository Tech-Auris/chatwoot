# The clinic's patient: the person who is seen, not the WhatsApp number that writes. One contact
# can hold several patients (a mother booking for herself and her son), and a patient can exist
# without a contact (registered at the front desk or by the ERP) until they show up on a channel.
# The CPF is not unique: a dependent may use the guardian's.
class Patient < ApplicationRecord
  include Auditable
  auditable filtered: %i[cpf birth_date patient_notes], label: ->(record) { record.name }

  belongs_to :account
  belongs_to :contact, optional: true

  before_validation :normalize_fields
  validates :name, presence: true
  validates :phone_number, allow_blank: true, format: { with: /\A\+[1-9]\d{1,14}\z/ }
  validates :email, allow_blank: true, format: { with: Devise.email_regexp }
  validate :cpf_checksum
  validate :contact_in_account
  after_commit :broadcast_change

  scope :ordered, -> { order(:name, :id) }

  def webhook_data
    { id: id, contact_id: contact_id, name: name, phone_number: phone_number, email: email, cpf: cpf,
      birth_date: birth_date&.iso8601, health_insurance: health_insurance, erp_patient_id: erp_patient_id,
      patient_notes: patient_notes }
  end

  private

  # Tells the open screens (contact, conversation panel, Prontuário) to reload the patients, so what
  # the AI writes through the API shows up at once. Only ids go out; the screens fetch the data.
  def broadcast_change
    contact_ids = [contact_id, *previous_changes['contact_id']].compact.uniq
    ActionCableBroadcastJob.perform_later(["account_#{account_id}"], 'patient.updated',
                                          { account_id: account_id, id: id, contact_ids: contact_ids })
  end

  def normalize_fields
    self.cpf = cpf.to_s.gsub(/\D/, '').presence
    self.email = email.to_s.strip.downcase.presence
    self.phone_number = phone_number.to_s.strip.presence
  end

  def cpf_checksum
    errors.add(:cpf, I18n.t('errors.patients.cpf.invalid')) if cpf.present? && !BrDocumentChecksum.valid_cpf?(cpf)
  end

  def contact_in_account
    errors.add(:contact_id, :invalid) if contact && contact.account_id != account_id
  end
end
