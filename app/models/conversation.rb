# == Schema Information
#
# Table name: conversations
#
#  id                     :integer          not null, primary key
#  additional_attributes  :jsonb
#  agent_last_seen_at     :datetime
#  ai_enabled             :boolean          default(TRUE), not null
#  assignee_last_seen_at  :datetime
#  cached_label_list      :text
#  contact_last_seen_at   :datetime
#  custom_attributes      :jsonb
#  first_reply_created_at :datetime
#  group_type             :integer          default("individual"), not null
#  identifier             :string
#  last_activity_at       :datetime         not null
#  origem                 :string
#  priority               :integer
#  snoozed_until          :datetime
#  status                 :integer          default("open"), not null
#  status_changed_at      :datetime
#  summary                :text
#  uuid                   :uuid             not null
#  waiting_since          :datetime
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :integer          not null
#  assignee_agent_bot_id  :bigint
#  assignee_id            :integer
#  campaign_id            :bigint
#  contact_id             :bigint           not null
#  contact_inbox_id       :bigint
#  display_id             :integer          not null
#  funnel_stage_id        :bigint
#  inbox_id               :integer          not null
#  loss_reason_id         :bigint
#  sla_policy_id          :bigint
#  team_id                :bigint
#
# Indexes
#
#  conv_acid_inbid_stat_asgnid_idx                    (account_id,inbox_id,status,assignee_id)
#  index_conversations_on_account_id                  (account_id)
#  index_conversations_on_account_id_and_display_id   (account_id,display_id) UNIQUE
#  index_conversations_on_account_id_and_group_type   (account_id,group_type)
#  index_conversations_on_account_id_and_origem       (account_id,origem)
#  index_conversations_on_assignee_id_and_account_id  (assignee_id,account_id)
#  index_conversations_on_campaign_id                 (campaign_id)
#  index_conversations_on_contact_id                  (contact_id)
#  index_conversations_on_contact_inbox_id            (contact_inbox_id)
#  index_conversations_on_first_reply_created_at      (first_reply_created_at)
#  index_conversations_on_funnel_stage_id             (funnel_stage_id)
#  index_conversations_on_id_and_account_id           (account_id,id)
#  index_conversations_on_identifier_and_account_id   (identifier,account_id)
#  index_conversations_on_inbox_id                    (inbox_id)
#  index_conversations_on_inbox_id_and_group_type     (inbox_id,group_type)
#  index_conversations_on_loss_reason_id              (loss_reason_id)
#  index_conversations_on_priority                    (priority)
#  index_conversations_on_status_and_account_id       (status,account_id)
#  index_conversations_on_status_and_priority         (status,priority)
#  index_conversations_on_team_id                     (team_id)
#  index_conversations_on_uuid                        (uuid) UNIQUE
#  index_conversations_on_waiting_since               (waiting_since)
#
# Foreign Keys
#
#  fk_rails_...  (funnel_stage_id => funnel_stages.id) ON DELETE => nullify
#  fk_rails_...  (loss_reason_id => loss_reasons.id) ON DELETE => nullify
#

class Conversation < ApplicationRecord
  include Auditable
  auditable only: %i[assignee_id ai_enabled], on: %i[update destroy], label: ->(record) { "##{record.display_id}" }

  include Labelable
  include LlmFormattable
  include ReopenTeamAssigneeHandler
  include ReopenAiHandoffHandler
  include AssignmentHandler
  include AiAssigneeSync
  include AutoAssignmentHandler
  include ActivityMessageHandler
  include UrlHelper
  include SortHandler
  include PushDataHelper
  include ConversationMuteHelpers

  validates :account_id, presence: true
  validates :inbox_id, presence: true
  validates :contact_id, presence: true
  before_validation :validate_additional_attributes
  before_validation :reset_agent_bot_when_assignee_present
  validates :additional_attributes, jsonb_attributes_length: true
  validates :custom_attributes, jsonb_attributes_length: true
  validates :uuid, uniqueness: true
  validates :origem, inclusion: { in: ::Contacts::OriginAttributionService::OPTIONS }, allow_nil: true
  validate :validate_referer_url

  enum status: { open: 0, resolved: 1, pending: 2, snoozed: 3 }
  enum priority: { low: 0, medium: 1, high: 2, urgent: 3 }
  enum group_type: { individual: 0, group: 1 }, _prefix: true

  scope :unassigned, -> { where(assignee_id: nil) }
  scope :assigned, -> { where.not(assignee_id: nil) }
  scope :assigned_to, ->(agent) { where(assignee_id: agent.id) }
  scope :sort_on_unread, lambda { |_direction|
    order(unread_messages_count_arel.desc).sort_on_last_activity_at('desc')
  }
  scope :unattended, -> { where(first_reply_created_at: nil).or(where.not(waiting_since: nil)) }
  scope :resolvable_not_waiting, lambda { |auto_resolve_after|
    return none if auto_resolve_after.to_i.zero?

    open.where('last_activity_at < ? AND waiting_since IS NULL', Time.now.utc - auto_resolve_after.minutes)
  }
  scope :resolvable_all, lambda { |auto_resolve_after|
    return none if auto_resolve_after.to_i.zero?

    open.where('last_activity_at < ?', Time.now.utc - auto_resolve_after.minutes)
  }

  scope :last_user_message_at, lambda {
    joins(
      "INNER JOIN (#{last_messaged_conversations.to_sql}) AS grouped_conversations
      ON grouped_conversations.conversation_id = conversations.id"
    ).sort_on_last_user_message_at
  }

  belongs_to :account
  belongs_to :inbox
  belongs_to :assignee, class_name: 'User', optional: true, inverse_of: :assigned_conversations
  belongs_to :assignee_agent_bot, class_name: 'AgentBot', optional: true
  belongs_to :contact
  belongs_to :contact_inbox
  belongs_to :team, optional: true
  belongs_to :campaign, optional: true
  belongs_to :funnel_stage, optional: true
  # Why the conversation was lost, while it sits on a stage that asks for one.
  belongs_to :loss_reason, optional: true

  has_many :appointments, dependent: :destroy_async
  has_many :quotes, dependent: :nullify
  has_many :open_appointments, -> { open }, class_name: 'Appointment', inverse_of: :conversation, dependent: nil
  has_many :mentions, dependent: :destroy_async
  has_many :messages, dependent: :destroy_async, autosave: true
  has_many :calls, dependent: :destroy_async
  has_one :csat_survey_response, dependent: :destroy_async
  has_many :conversation_participants, dependent: :destroy_async
  has_many :notifications, as: :primary_actor, dependent: :destroy_async
  has_many :attachments, through: :messages
  has_many :reporting_events, dependent: :destroy_async
  has_many :conversion_event_dispatches, dependent: :destroy_async
  has_many :scheduled_messages, dependent: :destroy
  has_many :follow_ups, dependent: :destroy_async
  # The most recent FUP, behind the badge on the funnel card and the header.
  has_one :latest_follow_up, -> { order(created_at: :desc, id: :desc) }, class_name: 'FollowUp', inverse_of: :conversation # rubocop:disable Rails/HasManyOrHasOneDependent
  has_many :recurring_scheduled_messages, dependent: :destroy
  has_many :automation_rule_pending_executions, dependent: :delete_all
  has_many :flow_executions, dependent: :destroy_async

  before_save :ensure_snooze_until_reset
  before_save :set_status_changed_at
  before_create :determine_conversation_status
  before_create :ensure_waiting_since

  after_update_commit :execute_after_update_commit_callbacks
  after_create_commit :notify_conversation_creation
  after_create_commit :load_attributes_created_by_db_triggers

  delegate :auto_resolve_after, to: :account

  def can_reply?
    Conversations::MessageWindowService.new(self).can_reply?
  end

  # WhatsApp Cloud only accepts an approved template once the 24h window is closed.
  def requires_whatsapp_template?
    channel = inbox.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud' && !can_reply?
  end

  def language
    additional_attributes&.dig('conversation_language')
  end

  # Be aware: The precision of created_at and last_activity_at may differ from Ruby's Time precision.
  # Our DB column (see schema) stores timestamps with second-level precision (no microseconds), so
  # if you assign a Ruby Time with microseconds, the DB will truncate it. This may cause subtle differences
  # if you compare or copy these values in Ruby, also in our specs
  # So in specs rely on to be_with(1.second) instead of to eq()
  # TODO: Migrate to use a timestamp with microsecond precision
  def last_activity_at
    self[:last_activity_at] || created_at
  end

  def last_incoming_message
    messages.where(account_id: account_id)&.incoming&.last
  end

  # WhatsApp Cloud API messaging window state (nil for non-Cloud channels).
  # A CTWA-originated conversation carries a 72h free-response window; a
  # regular reply from the customer opens the standard 24h window. Outside
  # both, only an approved template can start a new one — Meta charges per
  # template category, and from 01/10/2026 service messages sent inside a
  # standard window also cost R$ 0,035 each (after a 1000/month free tier
  # per phone number).
  #
  # Baileys and legacy providers don't share that pricing model, so the
  # method returns nil there and the front hides the chip.
  def messaging_window
    return nil unless whatsapp_cloud_channel?

    active_messaging_window(72.hours, last_ctwa_referral_at, 'ctwa_72h') ||
      active_messaging_window(24.hours, last_inbound_reply_at, 'standard_24h') ||
      { kind: 'closed', opened_at: nil, expires_at: nil }
  end

  def toggle_status
    # FIXME: implement state machine with aasm
    self.status = open? ? :resolved : :open
    self.status = :open if pending? || snoozed?
    save # rubocop:disable Rails/SaveBang
  end

  # AI status the dashboard should display. The account-level flag picks the
  # source so existing automations (n8n watching the `agente-off` label) keep
  # working until each account is migrated to the persisted attribute.
  def ai_status_enabled?
    return ai_enabled if account.ai_status_uses_attribute?

    label_list.exclude?('agente-off')
  end

  # Flips the AI status using whichever source the account is configured for.
  # In legacy mode this toggles the `agente-off` label; in attribute mode it
  # flips the column. Returns the new state.
  def toggle_ai_status!
    set_ai_status!(!ai_status_enabled?)
  end

  # The flow (Configurações → Fluxos) holding this conversation or parked on the Secretária, if any.
  def active_flow_execution
    flow_executions.conversational.order(:id).last
  end

  # Unfinished execution for payloads; nil when the account has no flow builder.
  def flow_execution_push_data
    return unless account.feature_flow_builder?

    active_flow_execution&.push_data
  end

  # The Secretária would answer this conversation right now: she serves its inbox and nothing forces
  # the AI off (Conversations::AiAutoOffService). Read on reopen and by the flow's Secretária block.
  def secretary_can_answer?
    secretary_unavailable_reason.nil?
  end

  def secretary_unavailable_reason
    return :no_secretary if account.account_secretary&.version_for(inbox).blank?

    Conversations::AiAutoOffService.reason_for(self)
  end

  # Sets the AI status to an explicit boolean. Idempotent: a second call with
  # the same value is a noop. Respects the account's mode (legacy label vs
  # attribute column) so external integrations don't have to know which is in
  # use. Returns the new state.
  def set_ai_status!(enabled)
    desired = ActiveModel::Type::Boolean.new.cast(enabled)
    if account.ai_status_uses_attribute?
      update!(ai_enabled: desired) unless ai_enabled == desired
      ai_enabled
    else
      sync_legacy_ai_label(desired)
      desired
    end
  end

  private

  def sync_legacy_ai_label(desired)
    labels = Array(label_list)
    has_off_label = labels.include?('agente-off')
    return if desired == !has_off_label

    new_labels = desired ? labels - ['agente-off'] : labels + ['agente-off']
    update!(label_list: new_labels)
  end

  def active_messaging_window(duration, opened_at, kind)
    return nil if opened_at.blank?

    expires_at = opened_at + duration
    return nil if expires_at <= Time.current

    { kind: kind, opened_at: opened_at, expires_at: expires_at }
  end

  def whatsapp_cloud_channel?
    channel = inbox&.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud'
  end

  # Last inbound message that came from a Click-to-WhatsApp ad: its referral
  # carries the ad click id (`ctwa_clid`) Meta only sends for ads. A referral
  # without it (a post, a link preview) does not open the 72h window.
  # Fast path: skip the scan if the conversation has never received a CTWA.
  # `additional_attributes.campaign_referral` gets rewritten on every new
  # CTWA touch, so a blank value here means the conversation has no CTWA
  # history to look up.
  def last_ctwa_referral_at
    return nil if additional_attributes&.dig('campaign_referral').blank?

    # `#>>'{}'` unwraps the legacy double-encoded `content_attributes` json
    # (Rails' `store coder: JSON` on the Message model) before jsonb traversal.
    # Same pattern as Message.hide_removed_reactions.
    messages.where(account_id: account_id).incoming
            .where("((content_attributes#>>'{}')::jsonb -> 'referral' ->> 'ctwa_clid') <> ''")
            .maximum(:created_at)
  end

  def last_inbound_reply_at
    # `account_id` lets the lookup stop at the end of the conversation/account/type index range
    # instead of reading every message of the conversation.
    messages.where(account_id: account_id).incoming.where(private: false).maximum(:created_at)
  end

  public

  def toggle_priority(priority = nil)
    self.priority = priority.presence
    save!
  end

  def bot_handoff!(dispatch_event: true)
    update!(waiting_since: Time.current) if waiting_since.blank?
    open!
    dispatch_bot_handoff_event if dispatch_event
  end

  def dispatch_bot_handoff_event
    dispatcher_dispatch(CONVERSATION_BOT_HANDOFF)
  end

  def unread_messages
    agent_last_seen_at.present? ? messages.created_since(agent_last_seen_at) : messages
  end

  def assignee_unread_messages
    assignee_last_seen_at.present? ? messages.created_since(assignee_last_seen_at) : messages
  end

  def unread_incoming_messages
    unread_messages.where(account_id: account_id).incoming.last(10)
  end

  def cached_label_list_array
    (cached_label_list || '').split(',').map(&:strip)
  end

  def notifiable_assignee_change?
    return false unless saved_change_to_assignee_id?
    return false if assignee_id.blank?
    return false if self_assign?(assignee_id)

    true
  end

  # Virtual attribute till we switch completely to polymorphic assignee
  def assignee_type
    return 'AgentBot' if assignee_agent_bot_id.present?
    return 'User' if assignee_id.present?

    nil
  end

  def assigned_entity
    assignee_agent_bot || assignee
  end

  def tweet?
    inbox.inbox_type == 'Twitter' && additional_attributes['type'] == 'tweet'
  end

  def self.unread_messages_count_arel
    messages = Message.arel_table
    conversations = arel_table
    unread_messages = messages
                      .project(messages[:id].count)
                      .where(unread_messages_condition(messages, conversations))

    Arel::Nodes::Grouping.new(unread_messages.ast)
  end

  def self.unread_messages_condition(messages, conversations)
    messages[:conversation_id].eq(conversations[:id])
                              .and(messages[:account_id].eq(conversations[:account_id]))
                              .and(messages[:message_type].eq(Message.message_types[:incoming]))
                              .and(
                                conversations[:agent_last_seen_at].eq(nil)
                                  .or(messages[:created_at].gt(conversations[:agent_last_seen_at]))
                              )
  end

  def recent_messages
    messages.chat.last(5)
  end

  def csat_survey_link
    "#{ENV.fetch('FRONTEND_URL', nil)}/survey/responses/#{uuid}"
  end

  # The badge on the funnel card and the header: `running` while a FUP waits
  # for the patient, `failed` when its message did not go out, `ended` when
  # the sequence finished without an answer. Hidden once the patient came
  # back or the conversation was closed. `total` is how many FUPs the account
  # runs, so the badge draws one slice per FUP.
  def follow_up_badge
    follow_up = latest_follow_up
    return unless follow_up&.outcome_waiting? || follow_up&.outcome_no_response?

    configured = Array(account.settings&.dig('follow_up', 'steps')).size
    { step: follow_up.step, total: [configured, follow_up.step].max, delay_minutes: follow_up.delay_minutes,
      delivery_status: follow_up.delivery_status, state: follow_up_badge_state(follow_up), created_at: follow_up.created_at.to_i }
  end

  def dispatch_conversation_updated_event(previous_changes = nil, broadcast_metadata: nil)
    dispatcher_dispatch(CONVERSATION_UPDATED, previous_changes, broadcast_metadata: broadcast_metadata)
  end

  private

  def follow_up_badge_state(follow_up)
    return 'ended' if follow_up.outcome_no_response?

    follow_up.delivery_failed? ? 'failed' : 'running'
  end

  def execute_after_update_commit_callbacks
    handle_resolved_status_change
    settle_follow_up_on_handoff
    notify_status_change
    create_activity
    notify_conversation_updation
    trigger_marketing_conversion_for_added_labels
  end

  # Fires the `label_added` marketing trigger for each label that was
  # ADDED in this update (deltas only, never removals). Relies on
  # `cached_label_list` being a real column — the taggable gem keeps it in
  # sync when `label_list` changes, so `saved_change_to_cached_label_list?`
  # is the reliable signal. Silently swallows errors so a broken integration
  # never blocks the label edit itself.
  def trigger_marketing_conversion_for_added_labels
    return unless saved_change_to_cached_label_list?

    added = added_labels_in_last_save
    return if added.empty?

    added.each { |label| fire_marketing_label_trigger(label) }
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: account).capture_exception
  end

  def added_labels_in_last_save
    before, after = saved_changes['cached_label_list']
    to_list = ->(csv) { (csv || '').split(',').map(&:strip).reject(&:empty?) }
    to_list.call(after) - to_list.call(before)
  end

  def fire_marketing_label_trigger(label)
    ::Marketing::TriggerConversionEventsService.new(
      conversation: self,
      trigger_type: 'label_added',
      trigger_config: { 'label' => label }
    ).perform
  end

  # The n8n FUP stops when the AI is off or the conversation is resolved, so
  # the FUP still waiting would never get an outcome.
  def settle_follow_up_on_handoff
    outcome = if saved_change_to_status? && resolved? then :closed
              elsif ai_turned_off_in_last_save? then :interrupted
              end
    FollowUp.settle_latest!(self, outcome) if outcome
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: account).capture_exception
  end

  def ai_turned_off_in_last_save?
    if account.ai_status_uses_attribute?
      saved_change_to_ai_enabled? && !ai_enabled
    else
      saved_change_to_cached_label_list? && added_labels_in_last_save.include?('agente-off')
    end
  end

  def handle_resolved_status_change
    # When conversation is resolved, clear waiting_since using update_column to avoid callbacks
    return unless saved_change_to_status? && status == 'resolved'

    # rubocop:disable Rails/SkipsModelValidations
    update_column(:waiting_since, nil)
    # rubocop:enable Rails/SkipsModelValidations
  end

  def ensure_snooze_until_reset
    self.snoozed_until = nil unless snoozed?
  end

  def set_status_changed_at
    self.status_changed_at = Time.current if new_record? || status_changed?
  end

  def ensure_waiting_since
    self.waiting_since = created_at
  end

  def validate_additional_attributes
    self.additional_attributes = {} unless additional_attributes.is_a?(Hash)
  end

  def reset_agent_bot_when_assignee_present
    return if assignee_id.blank?

    self.assignee_agent_bot_id = nil
  end

  def determine_conversation_status
    # A WhatsApp history import creates the conversation already resolved.
    return if Current.history_import

    self.status = :resolved and return if contact.blocked?

    return handle_campaign_status if campaign.present?

    # TODO: make this an inbox config instead of assuming bot conversations should start as pending
    self.status = :pending if inbox.active_bot?
  end

  def handle_campaign_status
    # If campaign has no sender (bot-initiated) and inbox has active bot, let bot handle it
    self.status = :pending if campaign.sender_id.nil? && inbox.active_bot?
  end

  def notify_conversation_creation
    # An imported (WhatsApp history) conversation is old news: no webhooks, AI
    # secretary, automations or notifications.
    return if Current.history_import

    dispatcher_dispatch(CONVERSATION_CREATED)
  end

  def notify_conversation_updation
    return unless previous_changes.keys.present? && allowed_keys?

    dispatch_conversation_updated_event(previous_changes)
  end

  def list_of_keys
    %w[team_id assignee_id assignee_agent_bot_id status snoozed_until custom_attributes label_list waiting_since
       first_reply_created_at priority ai_enabled]
  end

  def allowed_keys?
    (
      previous_changes.keys.intersect?(list_of_keys) ||
      (previous_changes['additional_attributes'].present? &&
       previous_changes['additional_attributes'][1].keys.intersect?(%w[conversation_language campaign_referral])) ||
      call_attributes_changed?
    )
  end

  # Call lifecycle writes (call_status/call_direction) rebroadcast conversation_updated. Compares
  # before/after values: once the keys exist, any other additional_attributes write would match.
  def call_attributes_changed?
    return false if previous_changes['additional_attributes'].blank?

    before, after = previous_changes['additional_attributes']
    %w[call_status call_direction].any? { |key| (before || {})[key] != (after || {})[key] }
  end

  def load_attributes_created_by_db_triggers
    # Display id is set via a trigger in the database
    # So we need to specifically fetch it after the record is created
    # We can't use reload because it will clear the previous changes, which we need for the dispatcher
    obj_from_db = self.class.find(id)
    self[:display_id] = obj_from_db[:display_id]
    self[:uuid] = obj_from_db[:uuid]
  end

  def notify_status_change
    {
      CONVERSATION_OPENED => -> { saved_change_to_status? && open? },
      CONVERSATION_RESOLVED => -> { saved_change_to_status? && resolved? },
      CONVERSATION_STATUS_CHANGED => -> { saved_change_to_status? },
      CONVERSATION_READ => -> { saved_change_to_contact_last_seen_at? },
      CONVERSATION_CONTACT_CHANGED => -> { saved_change_to_contact_id? }
    }.each do |event, condition|
      condition.call && dispatcher_dispatch(event, status_change)
    end
  end

  def dispatcher_dispatch(event_name, changed_attributes = nil, broadcast_metadata: nil)
    payload = { conversation: self, notifiable_assignee_change: notifiable_assignee_change?,
                changed_attributes: changed_attributes, performed_by: Current.executed_by }
    payload[:broadcast_metadata] = broadcast_metadata unless broadcast_metadata.nil?
    Rails.configuration.dispatcher.dispatch(event_name, Time.zone.now, **payload)
  end

  def conversation_status_changed_to_open?
    return false unless open?

    # saved_change_to_status? method only works in case of update
    true if previous_changes.key?(:id) || saved_change_to_status?
  end

  def create_label_change(user_name)
    return unless user_name

    previous_labels, current_labels = previous_changes[:label_list]
    return unless (previous_labels.is_a? Array) && (current_labels.is_a? Array)

    create_label_added(user_name, current_labels - previous_labels)
    create_label_removed(user_name, previous_labels - current_labels)
  end

  def validate_referer_url
    return unless additional_attributes['referer']

    self['additional_attributes']['referer'] = nil unless url_valid?(additional_attributes['referer'])
  end

  # creating db triggers
  trigger.before(:insert).for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end
end

Conversation.include_mod_with('Audit::Conversation')
Conversation.include_mod_with('Concerns::Conversation')
Conversation.prepend_mod_with('Conversation')
