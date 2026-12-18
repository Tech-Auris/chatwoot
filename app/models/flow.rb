# A visual attendance flow of an account (Configurações → Fluxos). The draft
# (`draft_graph`, `trigger`, `settings`) is what the editor changes; publishing
# freezes it into an immutable FlowVersion, which is what conversations run
# (FlowExecution). See Flows::Runner for the engine.
# == Schema Information
#
# Table name: flows
#
#  id                   :bigint           not null, primary key
#  activated_at         :datetime
#  archived_at          :datetime
#  auto_paused_at       :datetime
#  auto_paused_reason   :string
#  deleted_at           :datetime
#  description          :text
#  draft_graph          :jsonb            not null
#  draft_updated_at     :datetime
#  last_scheduled_at    :datetime
#  lock_version         :integer          default(0), not null
#  name                 :string           not null
#  secrets              :text
#  settings             :jsonb            not null
#  status               :integer          default("draft"), not null
#  tags                 :string           default([]), not null, is an Array
#  trigger              :jsonb            not null
#  webhook_token        :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  created_by_id        :bigint
#  folder_id            :bigint
#  published_version_id :bigint
#  updated_by_id        :bigint
#
# Indexes
#
#  index_flows_on_account_id     (account_id)
#  index_flows_on_folder_id      (folder_id)
#  index_flows_on_webhook_token  (webhook_token) UNIQUE
#
class Flow < ApplicationRecord
  include Auditable
  auditable except: %i[draft_graph draft_updated_at lock_version secrets published_version_id], label: ->(record) { record.name }

  TEST_LABEL = 'teste-fluxo'.freeze
  MAX_NODES = 150
  MAX_TAGS = 20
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
    'type' => 'manual', 'run_mode' => 'per_contact', 'inbox_scope' => 'selected', 'inbox_ids' => [], 'audience' => 'all',
    'exclude' => { 'label_ids' => [], 'funnel_stage_ids' => [], 'pipeline_stage_ids' => [], 'human_assigned' => false },
    'keywords' => [], 'keyword_match' => 'contains', 'keyword_scope' => 'first_message', 'cooldown_minutes' => nil,
    'event' => { 'event_name' => 'conversation_created', 'conditions' => [], 'execution_delay' => nil, 'execution_delay_trigger' => nil },
    'schedule' => { 'time' => '09:00', 'days' => [1, 2, 3, 4, 5], 'label_ids' => [], 'funnel_stage_ids' => [], 'pipeline_stage_ids' => [] },
    'pipeline_stage_ids' => []
  }.freeze
  TRIGGER_TYPES = %w[conversation_started keyword event pipeline_stage scheduled webhook manual].freeze

  belongs_to :account
  belongs_to :published_version, class_name: 'FlowVersion', optional: true
  belongs_to :folder, class_name: 'FlowFolder', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :updated_by, class_name: 'User', optional: true
  has_many :versions, class_name: 'FlowVersion', dependent: :destroy
  has_many :executions, class_name: 'FlowExecution', dependent: :destroy
  # The "Evento" trigger: a hidden automation rule (event, conditions, wait) whose only action starts
  # this flow, so events run through the Automations engine (AutomationRuleListener, delayed waits).
  has_one :trigger_rule, class_name: 'AutomationRule', dependent: :destroy
  has_many_attached :files
  has_secure_token :webhook_token

  encrypts :secrets if Chatwoot.encryption_configured?

  enum status: { draft: 0, active: 1, paused: 2, testing: 3 }

  # `lock_version` guards only the editor's draft (Api::V1::Accounts::FlowsController#update):
  # publishing or pausing must not make the open editor's next autosave a conflict.
  self.lock_optimistically = false

  validates :name, presence: true, length: { maximum: 255 }
  validate :live_needs_published_version
  validate :archived_never_live
  validate :folder_in_account

  before_validation :apply_defaults
  before_validation :normalize_tags
  before_save :stamp_activation
  before_save :clear_auto_pause, if: -> { status_changed? && live? }
  before_save :stamp_draft, if: :draft_graph_changed?
  after_commit :sync_trigger_rule, on: :update, if: -> { saved_changes.keys.intersect?(%w[status published_version_id deleted_at]) }

  scope :kept, -> { where(deleted_at: nil) }
  scope :live, -> { kept.where(status: %i[active testing]) }

  # "Fluxo 1", "Fluxo 2"… (like n8n's "My workflow N"): renamed in the editor.
  def self.default_name(account)
    prefix = I18n.t('flows.default_name', number: '')
    taken = account.flows.where('name LIKE ?', "#{sanitize_sql_like(prefix)}%").pluck(:name)
    numbers = taken.filter_map { |name| name.delete_prefix(prefix)[/\A\d+\z/]&.to_i }
    I18n.t('flows.default_name', number: (numbers.max || 0) + 1)
  end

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

  def live?
    active? || testing?
  end

  def deleted?
    deleted_at.present?
  end

  # Archived (like n8n): out of the list and never running, until it is unarchived. Only an
  # archived flow can be deleted.
  def archived?
    archived_at.present?
  end

  def nodes_count
    Array(draft_graph['nodes']).count { |node| Flows::GraphValidator::NOT_RUN_TYPES.exclude?(node['type']) }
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

  def trigger_type
    trigger['type']
  end

  # Paused by the system (Flows::CircuitBreaker), not by a person: the Fluxos screen says why. Turning
  # it back on clears the reason. Unfinished runs end normally, as on a manual pause.
  def auto_pause!(reason)
    with_lock do
      next unless live?

      update!(status: :paused, auto_paused_at: Time.current, auto_paused_reason: reason)
    end
  end

  private

  # Free-text tags to find flows on the Fluxos screen (like n8n's).
  def normalize_tags
    self.tags = Array(tags).map { |tag| tag.to_s.strip.truncate(50) }.compact_blank.uniq.first(MAX_TAGS)
  end

  def apply_defaults
    self.name = self.class.default_name(account) if name.blank? && account
    self.trigger = DEFAULT_TRIGGER.deep_merge(trigger.presence || {})
    self.settings = DEFAULT_SETTINGS.deep_merge(settings.presence || {})
    self.draft_graph = self.class.empty_graph if draft_graph.blank? || draft_graph['nodes'].blank?
  end

  def live_needs_published_version
    errors.add(:status, :not_published) if live? && published_version_id.nil?
  end

  def archived_never_live
    errors.add(:status, I18n.t('flows.errors.archived')) if live? && archived?
  end

  def folder_in_account
    errors.add(:folder, :invalid) if folder && folder.account_id != account_id
  end

  def sync_trigger_rule
    Flows::TriggerRuleSync.new(self).perform
  end

  def stamp_draft
    self.lock_version += 1 if persisted?
    self.draft_updated_at = Time.current
  end

  def clear_auto_pause
    self.auto_paused_at = nil
    self.auto_paused_reason = nil
  end

  def stamp_activation
    self.activated_at = Time.current if status_changed? && live? && activated_at.nil?
  end
end
