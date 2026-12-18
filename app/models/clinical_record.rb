# An entry of the patient's electronic medical record (Prontuário Auris, Padrão plan), written by a
# professional from a template (ClinicalFormTemplate), optionally for one appointment. While a
# draft only its author sees and changes it; once finalized it is immutable (`readonly?`): it can't
# be edited nor deleted, and corrections go as addenda (ClinicalRecordAddendum) with author and date.
#
# `content` holds the clinical content as JSON: `answers` (by field key) for forms, `text` for the
# text templates and `diagnoses` (CID-10 code + description). It is encrypted in the database once
# the Active Record encryption keys are set (Chatwoot.encryption_configured?), and never goes to the
# change history, which only records that it changed.
class ClinicalRecord < ApplicationRecord
  include Auditable

  CID_FORMAT = /\A[A-Z]\d{2}(\.?\d{1,2})?\z/

  auditable only: %i[kind title status finalized_at content], filtered: %i[content],
            label: ->(record) { "#{record.title} · #{record.patient.display_name}" }

  belongs_to :account
  belongs_to :patient
  belongs_to :professional
  belongs_to :appointment, optional: true
  belongs_to :template, class_name: 'ClinicalFormTemplate', foreign_key: :clinical_form_template_id, optional: true, inverse_of: false
  has_many :addenda, -> { order(:created_at, :id) }, class_name: 'ClinicalRecordAddendum', dependent: :restrict_with_error,
                                                     inverse_of: :clinical_record

  enum :status, { draft: 0, finalized: 1 }

  encrypts :content if Chatwoot.encryption_configured?

  validates :kind, inclusion: { in: ClinicalFormTemplate::KINDS }
  validates :title, presence: true
  validate :diagnoses_shape
  validate :content_present, if: :finalized?

  # The records a professional reads on a patient: the finalized ones and their own drafts.
  scope :visible_to, ->(professional) { finalized.or(where(professional_id: professional.id)) }
  scope :timeline, -> { order(Arel.sql('COALESCE(clinical_records.finalized_at, clinical_records.created_at) DESC'), id: :desc) }

  def readonly?
    super || (persisted? && status_in_database == 'finalized')
  end

  def form?
    ClinicalFormTemplate::FORM_KINDS.include?(kind)
  end

  def data
    JSON.parse(content.presence || '{}')
  end

  def answers
    data['answers'] || {}
  end

  def text
    data['text']
  end

  def diagnoses
    data['diagnoses'] || []
  end

  # Keeps only the template's fields and the CID codes in upper case.
  def data=(values)
    values = values.to_h.stringify_keys
    self.content = {
      'answers' => values['answers'].to_h.stringify_keys.slice(*fields.pluck('key')).compact_blank,
      'text' => values['text'].presence,
      'diagnoses' => Array(values['diagnoses']).map { |diagnosis| normalized_diagnosis(diagnosis.to_h.stringify_keys) }
    }.compact.to_json
  end

  # Locks the record. The {{cid}} variable of the text templates takes the record's diagnoses here.
  def finalize!
    self.content = data.merge('text' => text&.gsub('{{cid}}', diagnoses.pluck('code').join(', '))).compact.to_json if text
    update!(status: :finalized, finalized_at: Time.current)
  end

  private

  def normalized_diagnosis(diagnosis)
    { 'code' => diagnosis['code'].to_s.strip.upcase, 'description' => diagnosis['description'].to_s.strip }
  end

  def diagnoses_shape
    errors.add(:base, I18n.t('errors.clinical_records.invalid_cid')) if diagnoses.any? { |diagnosis| !diagnosis['code'].match?(CID_FORMAT) }
  end

  def content_present
    errors.add(:base, I18n.t('errors.clinical_records.empty')) if answers.empty? && text.blank?
  end
end
