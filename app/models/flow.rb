# A visual attendance flow of an account (Configurações → Fluxos). The draft
# (`draft_graph`, `trigger`, `settings`) is what the editor changes; publishing
# freezes it into an immutable FlowVersion, which is what conversations run
# (FlowExecution). See Flows::Runner for the engine.
class Flow < ApplicationRecord
  include Auditable
  auditable except: %i[draft_graph draft_updated_at lock_version secrets published_version_id], label: ->(record) { record.name }

  DEFAULT_ATTENDANCE = 'default_attendance'.freeze
  TEST_LABEL = 'teste-fluxo'.freeze
  MAX_NODES = 150
  SECRET_MASK = '••••'.freeze

  DEFAULT_SETTINGS = {
    'invalid_reply_message' => 'Não entendi 🙈 Responda com o número de uma das opções.',
    'max_attempts' => 3,
    'no_reply' => { 'reminder_minutes' => nil, 'reminder_message' => '', 'timeout_minutes' => 30,
                    'fallback' => { 'type' => 'end', 'team_id' => nil } },
    'stop_keywords' => [],
    'stop_action' => { 'type' => 'transfer', 'team_id' => nil },
    'restart_keywords' => []
  }.freeze

  DEFAULT_TRIGGER = {
    'type' => 'conversation_started', 'inbox_scope' => 'selected', 'inbox_ids' => [], 'audience' => 'all',
    'exclude' => { 'label_ids' => [], 'funnel_stage_ids' => [], 'pipeline_stage_ids' => [], 'human_assigned' => false },
    'keywords' => [], 'keyword_match' => 'contains', 'keyword_scope' => 'first_message', 'cooldown_minutes' => nil
  }.freeze

  belongs_to :account
  belongs_to :published_version, class_name: 'FlowVersion', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :updated_by, class_name: 'User', optional: true
  has_many :versions, class_name: 'FlowVersion', dependent: :destroy
  has_many :executions, class_name: 'FlowExecution', dependent: :destroy
  has_many_attached :files

  encrypts :secrets if Chatwoot.encryption_configured?

  enum status: { draft: 0, active: 1, paused: 2, testing: 3 }

  # `lock_version` guards only the editor's draft (Api::V1::Accounts::FlowsController#update):
  # publishing or pausing must not make the open editor's next autosave a conflict.
  self.lock_optimistically = false

  validates :name, presence: true, length: { maximum: 255 }
  validate :live_needs_published_version

  before_validation :apply_defaults
  before_save :stamp_activation
  before_save :stamp_draft, if: :draft_graph_changed?

  scope :kept, -> { where(deleted_at: nil) }
  scope :live, -> { kept.where(status: %i[active testing]) }

  def self.empty_graph
    {
      'nodes' => [
        { 'id' => 'start', 'type' => 'start', 'position' => { 'x' => 0, 'y' => 0 }, 'data' => {} },
        { 'id' => 'settings', 'type' => 'settings', 'position' => { 'x' => 0, 'y' => -160 }, 'data' => {} }
      ],
      'edges' => [],
      'viewport' => { 'x' => 0, 'y' => 0, 'zoom' => 1 }
    }
  end

  def system?
    system_key.present?
  end

  def live?
    active? || testing?
  end

  def deleted?
    deleted_at.present?
  end

  def nodes_count
    Array(draft_graph['nodes']).count { |node| %w[start settings].exclude?(node['type']) }
  end

  def unpublished_changes?
    published_version.nil? || draft_updated_at.to_i > published_version.published_at.to_i
  end

  def secret_values
    JSON.parse(secrets.presence || '{}')
  rescue JSON::ParserError
    {}
  end

  def secret_values=(values)
    self.secrets = values.to_json
  end

  # Unfinished executions, split by those the Secretária is conducting.
  def execution_counts
    executions.unfinished.group(Arel.sql("waiting_for = 'secretary'")).count
  end

  private

  def apply_defaults
    self.trigger = DEFAULT_TRIGGER.deep_merge(trigger.presence || {})
    self.settings = DEFAULT_SETTINGS.deep_merge(settings.presence || {})
    self.draft_graph = self.class.empty_graph if draft_graph.blank? || draft_graph['nodes'].blank?
  end

  def live_needs_published_version
    errors.add(:status, :not_published) if live? && published_version_id.nil?
  end

  def stamp_draft
    self.lock_version += 1 if persisted?
    self.draft_updated_at = Time.current
  end

  def stamp_activation
    self.activated_at = Time.current if status_changed? && live? && activated_at.nil?
  end
end
