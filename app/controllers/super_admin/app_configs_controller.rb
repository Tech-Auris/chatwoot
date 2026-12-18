class SuperAdmin::AppConfigsController < SuperAdmin::ApplicationController
  # OpenAI models of the Clínica virtual AI team (the clinic pays with its own key).
  VIRTUAL_CLINIC_MODEL_CONFIGS = %w[VIRTUAL_CLINIC_SECRETARY_MODEL VIRTUAL_CLINIC_MANAGER_MODEL VIRTUAL_CLINIC_MARKETING_MODEL].freeze

  before_action :set_config
  before_action :allowed_configs
  before_action :load_installation_configs, only: [:show, :create]
  before_action :validate_commercial_whatsapp, only: :create, if: -> { @config == 'commercial' }
  before_action :validate_api_limits, only: :create, if: :api_limits_submitted?
  # Other processes pick the new values up within ApiRateLimits::REFRESH_INTERVAL.
  after_action -> { ApiRateLimits.reset! }, only: :create, if: :api_limits_submitted?

  API_LIMIT_KEYS = %w[API_INTERNAL_IPS API_RATE_LIMIT_PER_IP API_RATE_LIMIT_PER_TOKEN API_RATE_LIMIT_MESSAGES_PER_INBOX].freeze
  # Settings screens that show some of their settings together in a bordered
  # block, by title. Settings outside every group render one per row above.
  CONFIG_GROUPS = {
    'general' => {
      'Follow-up' => %w[FOLLOW_UP_END_WAIT_MINUTES],
      'Indicador de preço do WhatsApp' => %w[WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED],
      'Limites da API' => API_LIMIT_KEYS
    },
    'commercial' => {
      'WhatsApp de cobrança' => %w[BILLING_WHATSAPP_ACCOUNT_ID BILLING_WHATSAPP_INBOX_ID],
      'Tokens da IA' => %w[TOKEN_PAYMENT_METHOD_REQUIRED],
      'Régua de inadimplência' => %w[BILLING_LADDER_LEGACY_MONTHLY_ENABLED]
    }
  }.freeze

  helper_method :config_groups, :ungrouped_config_keys
  def show
    # Read the model so `SerializedValueCoder` is applied — a `.pluck` on
    # `serialized_value` returns the raw column (YAML string for rows
    # written by upstream, native hash for newer ones) and the string
    # branch answers `nil` to `['value']`, which then renders the secret
    # field empty in the form. Empty form field + the guard in `create`
    # used to be enough to wipe the row on Submit.
    @app_config = InstallationConfig.where(name: @allowed_configs)
                                    .to_h { |config| [config.name, config.value] }
    load_commercial_whatsapp_options if @config == 'commercial'
  end

  def create
    errors = []
    params['app_config'].each do |key, value|
      next unless @allowed_configs.include?(key)
      # A password field renders as dots and browsers do not always echo
      # the current value back on paste / autofill. Submitting an empty
      # secret would have wiped a live credential (Stripe/AsaaS/Inter),
      # so treat "blank secret input" as "leave it alone". Clearing a
      # secret on purpose is a console operation, not a form gesture.
      next if secret_config?(key) && value.to_s.empty?

      i = InstallationConfig.where(name: key).first_or_create!(value: value, locked: false)
      i.value = value
      errors.concat(i.errors.full_messages) unless i.save
    end

    if errors.any?
      redirect_to super_admin_app_config_path(config: @config), alert: errors.join(', ')
    else
      redirect_to super_admin_settings_path, flash: success_flash
    end
  end

  private

  def set_config
    @config = params[:config] || 'general'
  end

  def config_groups
    CONFIG_GROUPS.fetch(@config, {})
  end

  def ungrouped_config_keys
    @allowed_configs - config_groups.values.flatten
  end

  def api_limits_submitted?
    params.fetch('app_config', {}).key?('API_INTERNAL_IPS')
  end

  # Loaded once for both the `show` (form render) and `create` (submit
  # guard) so the two agree on what "type: secret" means.
  def load_installation_configs
    @installation_configs = ConfigLoader.new.general_configs.each_with_object({}) do |config_hash, result|
      result[config_hash['name']] = config_hash.except('name')
    end
  end

  def secret_config?(key)
    @installation_configs[key]&.dig('type') == 'secret'
  end

  # Settings → Commercial picks the WhatsApp the proposal messages go out
  # from: an account, then one of that account's inboxes (the form filters
  # the inbox list by the account picked).
  def load_commercial_whatsapp_options
    @account_options = Account.order(:name).pluck(:id, :name)
    @inbox_options = Inbox.order(:name).pluck(:id, :name, :account_id)
  end

  def validate_commercial_whatsapp
    error = commercial_whatsapp_error(params.fetch('app_config', {}))
    redirect_to super_admin_app_config_path(config: @config), alert: error if error
  end

  def validate_api_limits
    invalid = ApiRateLimits.invalid_entries(params.dig('app_config', 'API_INTERNAL_IPS'))
    return if invalid.empty?

    redirect_to super_admin_app_config_path(config: @config), alert: "IP ou faixa inválida: #{invalid.join(', ')}"
  end

  # Only checked when the form carries the WhatsApp fields. The billing
  # WhatsApp may be left blank (no billing number yet).
  def commercial_whatsapp_error(values)
    return unless values.key?('COMMERCIAL_WHATSAPP_INBOX_ID')
    return 'A caixa escolhida não pertence à conta escolhida' unless
      Inbox.exists?(id: values['COMMERCIAL_WHATSAPP_INBOX_ID'], account_id: values['COMMERCIAL_WHATSAPP_ACCOUNT_ID'])
    return 'A caixa de cobrança escolhida não pertence à conta escolhida' if
      values['BILLING_WHATSAPP_INBOX_ID'].present? &&
      !Inbox.exists?(id: values['BILLING_WHATSAPP_INBOX_ID'], account_id: values['BILLING_WHATSAPP_ACCOUNT_ID'])

    'Informe o horário do lembrete no formato HH:MM' unless values['COMMERCIAL_RESERVATION_REMINDER_TIME'].to_s.match?(/\A([01]\d|2[0-3]):[0-5]\d\z/)
  end

  # Auris-only settings screens, kept apart from the upstream mapping so
  # syncing chatwoot/chatwoot doesn't conflict on every new entry.
  def auris_config_mapping
    {
      # Only the API key is user-editable; CLICKUP_WEBHOOK_ID and
      # CLICKUP_WEBHOOK_SECRET are populated automatically by
      # Integrations::Clickup::RegisterWebhookJob after the key is saved.
      'clickup' => %w[CLICKUP_API_KEY CLICKUP_PIPELINE_LIST_ID CLICKUP_TEMPLATE_ALERT_TASK_ID],
      # Stripe integration behind the Financeiro section. Single secret key per
      # installation — every Financeiro screen reads it through
      # Integrations::Stripe::Client.
      'stripe' => %w[STRIPE_SECRET_KEY STRIPE_WEBHOOK_SECRET],
      # AsaaS is where card and boleto instalment sales are charged. The
      # webhook token guards the endpoint that auto-reconciles each parcel
      # so the finance team stops confirming boleto carnês by hand.
      'asaas' => %w[ASAAS_API_KEY ASAAS_MAX_INSTALLMENTS ASAAS_WEBHOOK_TOKEN],
      # Banco Inter is where PIX à-vista sales are charged. Every PIX sale
      # opens a dynamic cob tied to its own txid, and the webhook lands with
      # that same txid so the sale converts on its own. mTLS credentials
      # live here too — production terminates the webhook mTLS at the
      # reverse proxy on top of the shared secret in the URL path.
      'inter' => %w[INTER_CLIENT_ID INTER_CLIENT_SECRET INTER_CERT_PEM INTER_KEY_PEM INTER_PIX_KEY INTER_WEBHOOK_TOKEN],
      # Google Ads OAuth app credentials the Marketing Analytics integration
      # uses to refresh per-account tokens on spend syncs and conversion
      # uploads. Separate from GOOGLE_OAUTH_* (used for user login).
      'google_ads' => %w[GOOGLE_ADS_OAUTH_CLIENT_ID GOOGLE_ADS_OAUTH_CLIENT_SECRET],
      # The page a prospect opens. It is not the console and not the product:
      # it carries the sales logo and the PIX code the company is paid to.
      # Also where the proposal messages to leads go out from on WhatsApp (an
      # account and one of its inboxes — the main seller's number), when the
      # reservation's last-day reminder is sent, and the webhook called once a
      # sale becomes an account (Sales::AccountCreatedWebhookJob), plus the
      # Meta pixel the paid sale is reported to (Sales::MetaPurchaseService).
      # The billing WhatsApp (Billing::OverdueNoticeService) is a separate
      # number on purpose: billing never goes out from the seller's one.
      # TOKEN_PAYMENT_METHOD_REQUIRED turns on Billing::TokenPaymentRequirement and
      # BILLING_LADDER_LEGACY_MONTHLY_ENABLED Billing::LegacyMonthlyOverdueScan.
      'commercial' => %w[SALES_PROPOSAL_LOGO SALES_PIX_PAYLOAD SALES_TERMS_URL
                         COMMERCIAL_WHATSAPP_ACCOUNT_ID COMMERCIAL_WHATSAPP_INBOX_ID COMMERCIAL_RESERVATION_REMINDER_TIME
                         COMMERCIAL_ACCOUNT_ADMIN_USER_ID COMMERCIAL_ACCOUNT_WEBHOOK_URL COMMERCIAL_ACCOUNT_WEBHOOK_SECRET
                         COMMERCIAL_META_PIXEL_ID COMMERCIAL_META_CAPI_TOKEN COMMERCIAL_META_TEST_EVENT_CODE
                         COMMERCIAL_UPGRADE_CLICKUP_LIST_ID COMMERCIAL_UPGRADE_NOTIFY_PHONE BILLING_WHATSAPP_ACCOUNT_ID BILLING_WHATSAPP_INBOX_ID
                         TOKEN_PAYMENT_METHOD_REQUIRED BILLING_LADDER_LEGACY_MONTHLY_ENABLED],
      # The AI secretary's user ("IA | Auris"): assigning a conversation to it
      # turns the AI status on, unassigning it turns it off. The clinic context
      # webhook tells n8n to rewrite one clinic's cache (Clinic::ContextUpdatedJob).
      'secretary' => %w[SECRETARY_AI_USER_ID CLINIC_CONTEXT_WEBHOOK_URL CLINIC_CONTEXT_WEBHOOK_SECRET],
      # E-signature of the semiannual/annual contracts in the hiring area. The
      # token's Autentique user is who signs for Auris, automatically.
      'autentique' => %w[AUTENTIQUE_API_TOKEN AUTENTIQUE_WEBHOOK_SECRET AUTENTIQUE_SANDBOX],
      # No form fields: only the generated webhook secret of automations and macros
      # (AutomationRules::WebhookSecret), shown with copy and rotate.
      'automations' => []
    }
  end

  def allowed_configs
    mapping = {
      'facebook' => %w[FB_APP_ID FB_VERIFY_TOKEN FB_APP_SECRET IG_VERIFY_TOKEN FACEBOOK_API_VERSION ENABLE_MESSENGER_CHANNEL_HUMAN_AGENT],
      'shopify' => %w[SHOPIFY_CLIENT_ID SHOPIFY_CLIENT_SECRET],
      'microsoft' => %w[AZURE_APP_ID AZURE_APP_SECRET],
      'email' => %w[MAILER_INBOUND_EMAIL_DOMAIN ACCOUNT_EMAILS_LIMIT ACCOUNT_EMAILS_PLAN_LIMITS],
      'linear' => %w[LINEAR_CLIENT_ID LINEAR_CLIENT_SECRET],
      'slack' => %w[SLACK_CLIENT_ID SLACK_CLIENT_SECRET],
      # rubocop:disable Layout/LineLength
      'instagram' => %w[INSTAGRAM_APP_ID INSTAGRAM_APP_SECRET INSTAGRAM_VERIFY_TOKEN INSTAGRAM_API_VERSION ENABLE_INSTAGRAM_CHANNEL_HUMAN_AGENT INSTAGRAM_AUTHORIZATION_ERROR_THRESHOLD],
      # rubocop:enable Layout/LineLength
      'tiktok' => %w[TIKTOK_APP_ID TIKTOK_APP_SECRET TIKTOK_API_VERSION],
      'whatsapp_embedded' => %w[WHATSAPP_APP_ID WHATSAPP_APP_SECRET WHATSAPP_CONFIGURATION_ID WHATSAPP_API_VERSION],
      'notion' => %w[NOTION_CLIENT_ID NOTION_CLIENT_SECRET],
      'google' => %w[GOOGLE_OAUTH_CLIENT_ID GOOGLE_OAUTH_CLIENT_SECRET GOOGLE_OAUTH_REDIRECT_URI ENABLE_GOOGLE_OAUTH_LOGIN],
      'captain' => %w[CAPTAIN_OPEN_AI_API_KEY CAPTAIN_OPEN_AI_MODEL CAPTAIN_OPEN_AI_ENDPOINT] + VIRTUAL_CLINIC_MODEL_CONFIGS
    }.merge(auris_config_mapping)

    @allowed_configs = mapping.fetch(
      @config,
      %w[ENABLE_ACCOUNT_SIGNUP FIREBASE_PROJECT_ID FIREBASE_CREDENTIALS WEBHOOK_TIMEOUT MAXIMUM_FILE_UPLOAD_SIZE WIDGET_TOKEN_EXPIRY] +
        general_auris_configs
    )
  end

  # Auris settings on the General screen. The default wait after the last FUP
  # (AccountFollowUp) for accounts without their own. The messaging-window chip on WhatsApp
  # Cloud conversations: the backend always computes it for n8n and webhooks,
  # this only decides whether the dashboard shows it. Rack::Attack reads the
  # API limits on every request (see ApiRateLimits). How long the activity log
  # keeps its rows (ActivityLogs::PurgeJob).
  def general_auris_configs
    %w[FOLLOW_UP_END_WAIT_MINUTES WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED ACTIVITY_LOG_RETENTION_MONTHS] + API_LIMIT_KEYS
  end

  def success_notice
    message = "#{@config.titleize} settings updated successfully"
    return message unless restart_required_config_saved?

    "#{message.delete_suffix('.')}. Restart Chatwoot web and worker processes to apply this change everywhere."
  end

  def success_flash
    restart_required_config_saved? ? { success: success_notice } : { notice: success_notice }
  end

  def restart_required_config_saved?
    params.fetch('app_config', {}).keys.intersect?(InstallationConfig::RESTART_REQUIRED_CONFIG_KEYS)
  end
end

SuperAdmin::AppConfigsController.prepend_mod_with('SuperAdmin::AppConfigsController')
