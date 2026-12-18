# == Schema Information
#
# Table name: accounts
#
#  id                               :integer          not null, primary key
#  ai_status_uses_attribute         :boolean          default(TRUE), not null
#  auto_resolve_duration            :integer
#  average_ticket                   :decimal(12, 2)
#  billing_ai_hold_reasons          :string           default([]), not null, is an Array
#  billing_hold_status              :integer
#  billing_invoice_url              :string
#  billing_ladder_track             :string
#  billing_overdue_since            :datetime
#  billing_suspended_at             :datetime
#  campaigns_live_chat_menu_enabled :boolean          default(FALSE), not null
#  campaigns_sms_menu_enabled       :boolean          default(FALSE), not null
#  clinic_onboarding_completed_at   :datetime
#  clinic_onboarding_completed_by_id :bigint
#  custom_attributes                :jsonb
#  domain                           :string(100)
#  email_contact                    :string
#  environment                      :integer          default("test"), not null
#  feature_flags                    :bigint           default(0), not null
#  feature_flags_ext_1              :bigint           default(0), not null
#  funnel_enabled                   :boolean          default(FALSE), not null
#  guid                             :string
#  help_center_menu_enabled         :boolean          default(FALSE), not null
#  inbox_view_menu_enabled          :boolean          default(FALSE), not null
#  internal_attributes              :jsonb            not null
#  limits                           :jsonb
#  locale                           :integer          default("pt_BR")
#  management_menu_enabled          :boolean          default(FALSE), not null
#  mcp_enabled                      :boolean          default(FALSE), not null
#  mcp_enabled_at                   :datetime
#  multi_language_ai                :boolean          default(FALSE), not null
#  name                             :string           not null
#  name_owner                       :string
#  phone_contact                    :string
#  reopen_hands_to_ai               :boolean          default(FALSE), not null
#  settings                         :jsonb
#  settings_macros_menu_enabled     :boolean          default(FALSE), not null
#  status                           :integer          default("active")
#  status_before_billing            :integer
#  support_email                    :string(100)
#  token_billing_enabled            :boolean          default(TRUE), not null
#  token_payment_method             :integer          default("none"), not null
#  token_payment_method_id          :string
#  token_payment_missing_since      :datetime
#  whatsapp_groups_enabled          :boolean          default(TRUE), not null
#  virtual_clinic_enabled           :boolean          default(FALSE), not null
#  created_at                       :datetime         not null
#  updated_at                       :datetime         not null
#  erp_source_id                    :bigint
#  mcp_enabled_by_id                :bigint
#  simulator_inbox_id               :bigint
#  stripe_customer_id               :string
#
# Indexes
#
#  index_accounts_on_billing_overdue_since  (billing_overdue_since) WHERE (billing_overdue_since IS NOT NULL)
#  index_accounts_on_erp_source_id       (erp_source_id)
#  index_accounts_on_guid                (guid) UNIQUE
#  index_accounts_on_status              (status)
#  index_accounts_on_stripe_customer_id  (stripe_customer_id) UNIQUE WHERE (stripe_customer_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (erp_source_id => erp_sources.id)
#  fk_rails_...  (mcp_enabled_by_id => users.id) ON DELETE => nullify
#

class Account < ApplicationRecord # rubocop:disable Metrics/ClassLength
  include Auditable
  auditable account: :id

  # used for multi-flag bitset columns
  include FlagShihTzu
  include Reportable
  include Featurable
  include CacheKeys
  include CaptainFeaturable
  include AccountEmailRateLimitable
  include AccountSettingsSchema
  include AccountFollowUp
  include AccountAiConfig
  include AccountAgentAssigneeTabs
  include FieldVersionable
  field_versionable :follow_up, :ai_config

  DEFAULT_QUERY_SETTING = {
    flag_query_mode: :bit_operator,
    check_for_column: false
  }.freeze

  validates :name, presence: true
  # Who answers for the clinic is typed on the Super Admin "New account" form
  # (SuperAdmin::AccountsController#create). Other ways in (signup, sale, API)
  # and edits of older accounts don't require it.
  validates :name_owner, :phone_contact, :email_contact, presence: true, on: :super_admin_create
  validates :guid, uniqueness: true, allow_nil: true
  normalizes :guid, with: ->(guid) { guid.strip.presence }
  # `domain` is the inbound email domain used to construct reply addresses
  # (see `inbound_email_domain`). Do not repurpose it for a website or any
  # non-mail-related domain.
  validates :domain, length: { maximum: 100 }
  validates_with JsonSchemaValidator,
                 schema: SETTINGS_PARAMS_SCHEMA,
                 attribute_resolver: ->(record) { record.settings }
  validate :validate_reporting_timezone
  validate :validate_support_email_format, if: :will_save_change_to_support_email?
  # The clinic's contact e-mail, confirmed by the manager in the guided setup (Clínica block).
  validates :email_contact, length: { maximum: 100 }, format: { with: /\A[^\s@]+@[^\s@]+\.[^\s@]{2,}\z/ },
                            allow_blank: true, if: :will_save_change_to_email_contact?

  store_accessor :settings, :auto_resolve_after, :auto_resolve_message, :auto_resolve_ignore_waiting

  store_accessor :settings, :audio_transcriptions, :auto_resolve_label
  store_accessor :settings, :captain_models, :captain_features
  store_accessor :settings, :reporting_timezone
  store_accessor :settings, :keep_pending_on_bot_failure
  store_accessor :settings, :captain_auto_resolve_mode
  # Whether the secretary swaps the prompt's <special_scenarios> block for the
  # list of SecretarySpecialScenario (instructions fetched on demand by the AI).
  store_accessor :settings, :allow_dynamic_special_scenario
  # When true, agents (role `agent`, no custom role) can no longer delete messages; see MessagePolicy.
  store_accessor :settings, :disable_agent_message_deletion
  # When true, a ticket opened by someone without `tickets.approve` waits for an approver before it
  # goes to Auris (ClickUp); see Tickets::CreateService.
  store_accessor :settings, :ticket_approval_required
  include AccountCaptainAutoResolve
  include AccountRevenueTracking

  has_many :account_users, dependent: :destroy_async
  has_many :access_profiles, dependent: :delete_all # the foreign key would block a deferred delete
  has_many :billing_events, class_name: 'AccountBillingEvent', dependent: :delete_all
  has_many :token_invoices, dependent: :delete_all
  has_many :agent_bot_inboxes, dependent: :destroy_async
  has_many :agent_bots, dependent: :destroy_async
  has_many :api_channels, dependent: :destroy_async, class_name: '::Channel::Api'
  has_many :articles, dependent: :destroy_async, class_name: '::Article'
  has_many :assignment_policies, dependent: :destroy_async
  has_many :automation_rules, dependent: :destroy_async
  has_many :flows, dependent: :destroy_async
  has_many :flow_folders, dependent: :delete_all
  has_many :flow_variables, dependent: :delete_all
  has_many :automation_rule_pending_executions, dependent: :delete_all
  has_many :macros, dependent: :destroy_async
  has_many :campaigns, dependent: :destroy_async
  has_many :audiences, dependent: :destroy_async
  has_many :canned_responses, dependent: :destroy_async
  has_many :categories, dependent: :destroy_async, class_name: '::Category'
  has_many :contacts, dependent: :destroy_async
  has_many :conversations, dependent: :destroy_async
  has_many :calls, dependent: :destroy_async
  has_many :csat_survey_responses, dependent: :destroy_async
  has_many :custom_attribute_definitions, dependent: :destroy_async
  has_many :custom_filters, dependent: :destroy_async
  has_many :dashboard_apps, dependent: :destroy_async
  has_many :data_imports, dependent: :destroy_async
  has_many :email_channels, dependent: :destroy_async, class_name: '::Channel::Email'
  has_many :facebook_pages, dependent: :destroy_async, class_name: '::Channel::FacebookPage'
  has_many :instagram_channels, dependent: :destroy_async, class_name: '::Channel::Instagram'
  has_many :tiktok_channels, dependent: :destroy_async, class_name: '::Channel::Tiktok'
  has_many :hooks, dependent: :destroy_async, class_name: 'Integrations::Hook'
  has_many :inboxes, dependent: :destroy_async
  has_many :secretary_special_scenarios, dependent: :delete_all
  has_many :secretary_resources, dependent: :delete_all
  has_many :secretary_confirmations, dependent: :delete_all
  has_many :secretary_confirmation_send_logs, dependent: :delete_all
  has_many :account_prompts, dependent: :delete_all
  has_many :account_integrations, dependent: :delete_all
  has_many :account_auris_configs, dependent: :delete_all
  has_many :internal_chat_categories, class_name: 'InternalChat::Category', dependent: :destroy_async
  has_many :internal_chat_channels, class_name: 'InternalChat::Channel', dependent: :destroy_async
  has_many :funnel_stage_changes, dependent: :destroy_async
  has_many :pipelines, dependent: :destroy_async
  has_many :pipeline_entries, dependent: :delete_all
  has_many :clinical_record_addenda, dependent: :delete_all
  has_many :clinical_records, dependent: :delete_all
  has_many :clinical_form_templates, dependent: :delete_all
  has_many :patients, dependent: :delete_all
  has_many :quotes, dependent: :destroy_async
  has_many :clinic_invoices, dependent: :destroy_async
  has_many :plan_upgrade_events, dependent: :delete_all
  has_many :schedule_blocks, dependent: :delete_all
  has_many :clinic_units, dependent: :destroy
  has_one :account_ai_profile, dependent: :destroy
  has_many :account_ai_tools, dependent: :destroy
  has_many :professionals, dependent: :destroy
  has_many :dashboard_migration_runs, dependent: :delete_all
  has_many :specialties, dependent: :destroy_async
  has_many :appointments, dependent: :destroy_async
  has_many :follow_ups, dependent: :destroy_async
  has_many :labels, dependent: :destroy_async
  has_many :marketing_integrations, dependent: :destroy_async
  has_many :marketing_pixels, dependent: :destroy_async
  has_many :conversion_events, dependent: :destroy_async
  has_many :tracked_links, dependent: :destroy_async
  has_many :conversion_event_dispatches, dependent: :destroy_async
  has_many :campaign_spends, dependent: :destroy_async
  has_many :line_channels, dependent: :destroy_async, class_name: '::Channel::Line'
  has_many :mentions, dependent: :destroy_async
  has_many :messages, dependent: :destroy_async
  has_many :notes, dependent: :destroy_async
  has_many :notification_settings, dependent: :destroy_async
  has_many :notifications, dependent: :destroy_async
  has_many :portals, dependent: :destroy_async, class_name: '::Portal'
  has_many :scheduled_messages, dependent: :destroy_async
  has_many :recurring_scheduled_messages, dependent: :destroy_async
  has_many :sms_channels, dependent: :destroy_async, class_name: '::Channel::Sms'
  has_many :teams, dependent: :destroy_async
  has_many :tickets, dependent: :destroy_async
  has_many :telegram_channels, dependent: :destroy_async, class_name: '::Channel::Telegram'
  has_many :twilio_sms, dependent: :destroy_async, class_name: '::Channel::TwilioSms'
  has_many :twitter_profiles, dependent: :destroy_async, class_name: '::Channel::TwitterProfile'
  has_many :users, through: :account_users
  has_many :web_widgets, dependent: :destroy_async, class_name: '::Channel::WebWidget'
  has_many :simulator_channels, dependent: :destroy_async, class_name: '::Channel::Simulator'
  has_many :webhooks, dependent: :destroy_async
  has_one :account_secretary, dependent: :destroy
  has_one :account_subscription, dependent: :destroy
  has_many :upgrade_orders, dependent: :delete_all # the foreign key would block a deferred delete
  has_many :license_renewals, dependent: :delete_all
  has_many :commercial_offers, dependent: :delete_all # after upgrade_orders, which point at them
  has_one :virtual_clinic_layout, dependent: :destroy
  has_many :virtual_clinic_agents, dependent: :destroy_async
  has_many :virtual_clinic_skills, dependent: :destroy_async
  has_many :virtual_clinic_audit_logs, dependent: :delete_all
  has_many :virtual_clinic_memories, dependent: :delete_all
  has_many :virtual_clinic_routines, dependent: :destroy_async
  has_many :virtual_clinic_routine_runs, dependent: :delete_all
  has_many :virtual_clinic_pending_actions, dependent: :delete_all
  has_many :virtual_clinic_pins, dependent: :delete_all
  has_many :virtual_clinic_alerts, dependent: :destroy_async
  has_many :virtual_clinic_summaries, dependent: :destroy_async
  has_many :whatsapp_channels, dependent: :destroy_async, class_name: '::Channel::Whatsapp'
  has_many :working_hours, dependent: :destroy_async

  has_one_attached :contacts_export

  enum :locale, LANGUAGES_CONFIG.map { |key, val| [val[:iso_639_1_code], key] }.to_h, prefix: true
  # Only `suspended` blocks the account. The others keep the team working and
  # only change what the n8n secretary does (see AccountStatus).
  STATUSES = { active: 0, suspended: 1, payment_pending: 2, ai_disabled: 3, ai_disabled_with_message: 4 }.freeze
  enum :status, STATUSES
  scope :accessible, -> { where.not(status: :suspended) }
  # Kept by the delinquency ladder (Billing::DelinquencyLadder): the status the
  # account had when the charge failed, and the one the ladder set last. When
  # the account is no longer in the latter, the team changed it by hand.
  enum :status_before_billing, STATUSES, prefix: true
  enum :billing_hold_status, STATUSES, prefix: true
  scope :billing_overdue, -> { where.not(billing_overdue_since: nil) }
  # How the postpaid token invoices are paid: the card saved in Stripe, a
  # boleto (Asaas) the finance team allowed, or nothing yet.
  enum :token_payment_method, { none: 0, card: 1, boleto: 2 }, prefix: true
  # `test` is the default for freshly created accounts; migrations backfill
  # existing accounts to `production` so the simulator banner/badge never
  # surfaces on live customer accounts without an explicit Super Admin flip.
  enum :environment, { test: 0, production: 1 }, prefix: :env, default: :test

  belongs_to :simulator_inbox, class_name: 'Inbox', optional: true
  # The ERP (or calendar) the clinic schedules in.
  belongs_to :erp_source, optional: true
  # The administrator who turned the Auris MCP on and accepted its term.
  belongs_to :mcp_enabled_by, class_name: 'User', optional: true

  scope :with_auto_resolve, -> { where("(settings ->> 'auto_resolve_after')::int IS NOT NULL") }

  after_initialize :apply_new_account_defaults, if: :new_record?
  before_validation :validate_limit_keys
  # n8n links the clinic in the Dashboard to the account through this guid.
  before_create { self.guid ||= SecureRandom.uuid }
  after_create_commit :notify_creation
  after_create_commit :setup_internal_chat
  after_create_commit :create_default_access_profiles
  after_create_commit :add_ai_user
  after_update :resume_delayed_automations, if: -> { saved_change_to_feature_delayed_automations? && feature_delayed_automations? }
  # Turning on the Prontuário Auris numbers the patients already registered, in creation order.
  after_update :number_patients, if: -> { saved_change_to_erp_enabled? && erp_enabled? }
  after_destroy :remove_account_sequences
  after_update_commit :clear_unread_conversation_counts_cache, if: :saved_change_to_feature_conversation_unread_counts?
  after_update_commit :push_whatsapp_groups_to_baileys, if: :saved_change_to_whatsapp_groups_enabled?
  after_update_commit :flow_builder_toggled, if: :saved_change_to_feature_flow_builder?
  after_commit :ensure_simulator_inbox!, on: %i[create update], if: :env_test?

  def secretary_version_name
    account_secretary&.secretary_version&.name
  end

  # "<AI provider> - <LLM>" for the Super Admin accounts grid.
  def ai_model_label
    model = account_secretary&.ai_model
    "#{model.ai_provider.name} - #{model.name}" if model
  end

  def agents
    users.where(account_users: { role: :agent })
  end

  def administrators
    users.where(account_users: { role: :administrator })
  end

  def managers
    users.where(account_users: { role: :manager })
  end

  # Administrators are the Auris team, so they stay out of assignment lists and
  # agent reports. The AI user ("IA | Auris") is an administrator too, but it
  # must stay assignable and visible, so it is the one exception. Professional logins don't see
  # conversations, so they are left out too.
  def non_internal_users
    users.where.not(account_users: { role: %i[administrator professional] }).or(users.where(id: Conversation.ai_user_id))
  end

  def ai_user
    users.find_by(id: Conversation.ai_user_id)
  end

  def all_conversation_tags
    # returns array of tags
    conversation_ids = conversations.pluck(:id)
    ActsAsTaggableOn::Tagging.includes(:tag)
                             .where(context: 'labels',
                                    taggable_type: 'Conversation',
                                    taggable_id: conversation_ids)
                             .map { |tagging| tagging.tag.name }
  end

  def accessible?
    !suspended?
  end

  # In the delinquency ladder: a Stripe charge failed and is not paid yet.
  def billing_overdue?
    billing_overdue_since.present?
  end

  # The AI is held off by billing for any reason (Billing::DelinquencyLadder):
  # the license ladder or a token reason.
  def billing_hold?
    billing_overdue? || billing_ai_hold_reasons.any?
  end

  # Suspended by the delinquency ladder, and still in the status it set. The
  # patients' messages are then kept, silently (see Dispatcher), instead of
  # dropped as in a suspension by the team.
  def holding_messages?
    suspended? && billing_suspended_at.present? && status == billing_hold_status
  end

  # Whether a message arriving from a channel is taken in.
  def receives_messages?
    accessible? || holding_messages?
  end

  # Where the clinic's calendar lives: recurring sends ("toda segunda às 09:00")
  # are worked out in it.
  def local_time_zone
    reporting_timezone.presence || 'America/Sao_Paulo'
  end

  def webhook_data
    {
      id: id,
      name: name,
      settings: auris_settings,
      follow_up: follow_up_payload,
      status: AccountStatus.find_by(status: status)&.webhook_data,
      llm: account_secretary&.ai_model&.webhook_data,
      # The clinic's ERP; the id is the Supabase integration_type id n8n routes on.
      erp_source: erp_source && { id: erp_source.id, name: erp_source.name }
    }
  end

  # Virtual reader consumed by the Super Admin `auris_settings` Administrate
  # field. Administrate instantiates each form field with
  # `resource.send(attribute_name)`, so this needs to respond. The keys
  # are the toggles rendered in the "Auris settings" grid; persistence goes
  # through `SuperAdmin::AccountsController#merge_auris_settings` on submit.
  def auris_settings
    {
      funnel_enabled: funnel_enabled,
      ai_status_uses_attribute: ai_status_uses_attribute,
      multi_language_ai: multi_language_ai,
      whatsapp_groups_enabled: whatsapp_groups_enabled,
      allow_dynamic_special_scenario: allow_dynamic_special_scenario || false,
      reopen_hands_to_ai: reopen_hands_to_ai,
      internal_onboarding_migrated: internal_onboarding_migrated,
      erp_enabled: erp_enabled
    }
  end

  # Sibling reader for the "Auris menus" Administrate field. Kept separate
  # from `auris_settings` on purpose: these flags are navigation/access
  # controls and intentionally don't ride along on webhook payloads
  # (which only forward `auris_settings`).
  def auris_menus
    {
      inbox_view_menu_enabled: inbox_view_menu_enabled,
      help_center_menu_enabled: help_center_menu_enabled,
      virtual_clinic_enabled: virtual_clinic_enabled
    }
  end

  # Virtual reader for the Super Admin "Clinic plan limits" field (ClinicPlanLimitsField).
  def clinic_plan_limits
    (limits || {}).stringify_keys.slice('clinic_units', 'professionals')
  end

  # Virtual reader for the Super Admin "AI assistant" block (AccountAiAssistantField reads the account).
  def account_ai_assistant
    account_ai_profile
  end

  def inbound_email_domain
    domain.presence || GlobalConfig.get('MAILER_INBOUND_EMAIL_DOMAIN')['MAILER_INBOUND_EMAIL_DOMAIN'] || ENV.fetch('MAILER_INBOUND_EMAIL_DOMAIN',
                                                                                                                   false)
  end

  def support_email
    super.presence || ENV.fetch('MAILER_SENDER_EMAIL') { GlobalConfig.get('MAILER_SUPPORT_EMAIL')['MAILER_SUPPORT_EMAIL'] }
  end

  def usage_limits
    {
      agents: ChatwootApp.max_limit.to_i,
      inboxes: ChatwootApp.max_limit.to_i
    }
  end

  def locale_english_name
    # the locale can also be something like pt_BR, en_US, fr_FR, etc.
    # the format is `<locale_code>_<country_code>`
    # we need to extract the language code from the locale
    account_locale = locale&.split('_')&.first
    ISO_639.find(account_locale)&.english_name&.downcase || 'english'
  end

  def onboarding_step
    step = custom_attributes['onboarding_step']
    return nil if step.blank?

    enrichment_key = format(Redis::Alfred::ACCOUNT_ONBOARDING_ENRICHMENT, account_id: id)
    Redis::Alfred.exists?(enrichment_key) ? 'enrichment' : step
  end

  # Ensure reset_cache_keys also drops the unread counts store so any account-level
  # cache reset propagates to the memoized counters.
  def reset_cache_keys
    super
    clear_unread_conversation_counts_cache
  end

  # Provisions the "Simulador" inbox the WhatsApp simulator widget will talk
  # to. Idempotent: skips when there's already a cached `simulator_inbox_id`
  # pointing at a live inbox (an account that flips test→prod→test keeps its
  # original inbox + history). When the cached id is stale (inbox manually
  # deleted), we silently reprovision so the simulator never breaks for the
  # user opening the banner button.
  #
  # Public so Super Admin's "Provisionar inbox do Simulador" button can
  # trigger it for prod accounts that don't get the `env_test`
  # auto-provisioning but still want a simulator for QA / demos.
  def ensure_simulator_inbox!
    return if simulator_inbox_id.present? && Inbox.exists?(id: simulator_inbox_id)

    ActiveRecord::Base.transaction do
      channel = Channel::Simulator.create!(account: self)
      inbox = inboxes.create!(name: 'Simulador', channel: channel)
      # rubocop:disable Rails/SkipsModelValidations
      update_column(:simulator_inbox_id, inbox.id)
      # rubocop:enable Rails/SkipsModelValidations
    end
  end

  # The versioned fields are keys of `settings` (see FieldVersionable).
  def field_value_before_last_save(field)
    attribute_before_last_save('settings')&.dig(field)
  end

  def field_versions_account_id
    id
  end

  def enable_mcp!(user)
    update!(mcp_enabled: true, mcp_enabled_at: Time.current, mcp_enabled_by: user)
  end

  def disable_mcp!
    update!(mcp_enabled: false, mcp_enabled_at: nil, mcp_enabled_by: nil)
  end

  private

  # Defaults of a new account; values given on creation (Super Admin form, import) win.
  # Set on initialize so the Super Admin "new account" form already shows them.
  def apply_new_account_defaults
    defaults = { 'allow_dynamic_special_scenario' => true, 'follow_up' => DEFAULT_FOLLOW_UP.deep_dup }
    self.settings = defaults.merge((settings || {}).stringify_keys)
  end

  def notify_creation
    Rails.configuration.dispatcher.dispatch(ACCOUNT_CREATED, Time.zone.now, account: self)
  end

  def setup_internal_chat
    InternalChat::DefaultChannelSetupService.new(account: self).perform
  end

  def create_default_access_profiles
    AccessProfile.ensure_defaults!(self)
  end

  # The secretary (n8n) acts through the AI user ("IA | Auris"); without it in
  # the account every Auris call answers 401 and the replies never land.
  def add_ai_user
    ai_user = User.find_by(id: Conversation.ai_user_id)
    return Rails.logger.warn("[Account##{id}] AI user not found (SECRETARY_AI_USER_ID), not added") if ai_user.nil?

    account_users.find_or_create_by!(user: ai_user) { |account_user| account_user.role = :administrator }
  end

  def clear_unread_conversation_counts_cache
    ::Conversations::UnreadCounts::Store.clear_account!(id)
  end

  # The QR Code connections learn the switch on their next setup; re-send it
  # now so turning groups on or off in Super Admin takes effect right away.
  # Flows reuse the delayed automations for their "Evento" waits, so the flow builder brings them on,
  # and the Automations move into Fluxos; turning it off ends every run in progress.
  def flow_builder_toggled
    return Flows::DisableAccountJob.perform_later(self) unless feature_flow_builder?

    enable_features!('delayed_automations') unless feature_delayed_automations?
    Flows::MigrateAutomationsJob.perform_later(self)
  end

  def number_patients
    Patient.assign_record_numbers!(self)
  end

  def push_whatsapp_groups_to_baileys
    whatsapp_channels.where(provider: 'baileys').where("provider_connection->>'connection' = ?", 'open').find_each do |channel|
      Channels::Whatsapp::BaileysConnectionCheckJob.perform_later(channel)
    end
  end

  def resume_delayed_automations
    AutomationRulePendingExecution.reschedule_paused(self)
  end

  trigger.after(:insert).for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  trigger.name('camp_dpid_before_insert').after(:insert).for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  def validate_limit_keys
    # method overridden in enterprise module
  end

  def validate_reporting_timezone
    return if reporting_timezone.blank? || ActiveSupport::TimeZone[reporting_timezone].present?

    errors.add(:reporting_timezone, I18n.t('errors.account.reporting_timezone.invalid'))
  end

  def validate_support_email_format
    value = attributes['support_email']
    return if value.blank?

    parsed = Mail::Address.new(value).address
    errors.add(:support_email, I18n.t('errors.account.support_email.invalid')) if parsed.blank?
  rescue Mail::Field::ParseError, Mail::Field::IncompleteParseError
    errors.add(:support_email, I18n.t('errors.account.support_email.invalid'))
  end

  def remove_account_sequences
    ActiveRecord::Base.connection.exec_query("drop sequence IF EXISTS camp_dpid_seq_#{id}")
    ActiveRecord::Base.connection.exec_query("drop sequence IF EXISTS conv_dpid_seq_#{id}")
  end
end

Account.prepend_mod_with('Account')
Account.prepend_mod_with('Account::PlanUsageAndLimits')
Account.include_mod_with('Concerns::Account')
Account.include_mod_with('Audit::Account')
