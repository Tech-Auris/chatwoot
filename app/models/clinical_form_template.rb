# A template of the electronic medical record (Configurações › Clínica › Modelos do prontuário).
# Anamnesis and evolution are forms: `fields` lists the questions ({ key, label, type, options }),
# of type text, choice (one of `options`), scale (0 to 10) or date. Certificate, exam request and
# report are a text (`body`) with the variables {{paciente}}, {{data}}, {{profissional}} and {{cid}}.
# A record keeps a copy of the fields it was written with, so editing a template never changes it.
class ClinicalFormTemplate < ApplicationRecord
  include Auditable

  FORM_KINDS = %w[anamnesis evolution].freeze
  TEXT_KINDS = %w[certificate exam_request report].freeze
  KINDS = (FORM_KINDS + TEXT_KINDS).freeze
  FIELD_TYPES = %w[text choice scale date].freeze

  auditable label: ->(template) { template.name }

  belongs_to :account

  before_validation :normalize_fields
  validates :name, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :body, presence: true, if: :text?
  validate :fields_shape, if: :form?

  scope :active, -> { where(active: true) }

  def form?
    FORM_KINDS.include?(kind)
  end

  def text?
    TEXT_KINDS.include?(kind)
  end

  # The body with the patient, today's date and the professional filled in; {{cid}} is filled when
  # the entry is finalized (ClinicalRecord#finalize!).
  def render_body(patient:, professional:)
    return unless text?

    today = Time.find_zone(Agenda::Sources::Bookings::TIME_ZONE).today.strftime('%d/%m/%Y')
    body.gsub('{{paciente}}', patient.full_name).gsub('{{data}}', today).gsub('{{profissional}}', professional.name)
  end

  private

  # Each field gets a stable key from its position when it has none (the answers are keyed by it).
  def normalize_fields
    self.fields = [] unless form?
    self.fields = Array(fields).each_with_index.map do |field, index|
      field = field.to_h.stringify_keys.slice('key', 'label', 'type', 'options')
      field['key'] = field['key'].presence || "field_#{index + 1}"
      field['options'] = Array(field['options']).map { |option| option.to_s.strip }.compact_blank if field['type'] == 'choice'
      field.compact
    end
  end

  def fields_shape
    errors.add(:fields, :blank) if fields.empty?
    errors.add(:fields, :invalid) if fields.any? { |field| !valid_field?(field) } || fields.pluck('key').uniq.size != fields.size
  end

  def valid_field?(field)
    field['label'].present? && FIELD_TYPES.include?(field['type']) && (field['type'] != 'choice' || field['options'].present?)
  end
end
