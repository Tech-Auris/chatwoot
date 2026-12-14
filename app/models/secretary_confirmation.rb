# The appointment reminders one account sends (the 24h `message`, and the
# 96h/72h/48h/today/2h/30m ones), read by the n8n `7. Confirmacoes` flows of
# its `versao_workflow`. Moved from the Supabase `confirmacoes` table, keeping
# its column names; an account can have several rows (one per calendar/unit).
class SecretaryConfirmation < ApplicationRecord
  # The versions the n8n flows ask for, newest first. V2 is stored as NULL,
  # since its flow asks for 'null,2'.
  WORKFLOW_VERSIONS = { '5.1' => 'V5.1 (atual)', '3' => 'V3', nil => 'V2 (legado)' }.freeze
  TEMPLATE_ATTRIBUTES = %w[message_96h message_72h message_48h message message_hj message_2h message_30m].freeze
  TEMPLATE_VARIABLES = %w[nome dia hora procedimento profissional].freeze
  TEMPLATE_VARIABLE_PATTERN = /\{\{\s*([^}]*?)\s*\}\}/

  include Auditable
  include FieldVersionable

  belongs_to :account

  # The clinic's change history shows that a reminder changed, not its text.
  auditable filtered: TEMPLATE_ATTRIBUTES, label: ->(confirmation) { "v#{confirmation.versao_workflow.presence || '2'}" }
  field_versionable(*TEMPLATE_ATTRIBUTES)

  # Set by the Super Admin form: rows imported from Supabase skip these checks,
  # and a legacy value only has to be fixed when that field is edited.
  attr_accessor :guided_form

  # Blank templates stay "" (n8n skips the reminder either way), but a blank
  # version must be NULL so the V2 flow, which asks for 'null', finds it.
  before_validation do
    self.versao_workflow = versao_workflow.presence
    self.inbox_id = inbox_id.presence
  end

  validates :versao_workflow, inclusion: { in: WORKFLOW_VERSIONS.keys }, if: -> { guided_form && versao_workflow_changed? }
  validates :inbox_id, presence: true, if: -> { guided_form && (new_record? || inbox_id_changed?) }
  validate :inbox_in_account, if: -> { guided_form && inbox_id.present? && (inbox_id_changed? || account_id_changed?) }
  validate :known_template_variables, if: :guided_form
  validate :some_template, if: -> { guided_form && (new_record? || TEMPLATE_ATTRIBUTES.any? { |attribute| attribute_changed?(attribute) }) }

  # `versions` as n8n asks for them: 'null' matches the rows without a version.
  scope :for_versions, lambda { |versions|
    where(versao_workflow: versions.map { |version| version == 'null' ? nil : version })
  }

  private

  def inbox_in_account
    errors.add(:inbox_id, :not_in_account) unless account&.inboxes&.exists?(id: inbox_id)
  end

  def known_template_variables
    TEMPLATE_ATTRIBUTES.select { |attribute| attribute_changed?(attribute) }.each do |attribute|
      unknown = self[attribute].to_s.scan(TEMPLATE_VARIABLE_PATTERN).flatten.uniq - TEMPLATE_VARIABLES
      unknown.each { |variable| add_unknown_variable_error(attribute, variable) }
    end
  end

  def add_unknown_variable_error(attribute, variable)
    suggestion = DidYouMean::SpellChecker.new(dictionary: TEMPLATE_VARIABLES).correct(variable).first
    if suggestion
      errors.add(attribute, :unknown_variable_with_suggestion, variable: "{{#{variable}}}", suggestion: "{{#{suggestion}}}")
    else
      errors.add(attribute, :unknown_variable, variable: "{{#{variable}}}")
    end
  end

  def some_template
    errors.add(:base, :no_template) if TEMPLATE_ATTRIBUTES.all? { |attribute| self[attribute].blank? }
  end
end
