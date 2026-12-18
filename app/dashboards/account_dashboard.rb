require 'administrate/base_dashboard'

class AccountDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.

  enterprise_attribute_types = if ChatwootApp.enterprise?
                                 attributes = {
                                   limits: AccountLimitsField
                                 }

                                 # Only show manually managed features in Chatwoot Cloud deployment
                                 attributes[:manually_managed_features] = ManuallyManagedFeaturesField if ChatwootApp.chatwoot_cloud?

                                 # Add all_features last so it appears after manually_managed_features
                                 attributes[:all_features] = AccountFeaturesField

                                 attributes
                               else
                                 {}
                               end

  # Timezone collection for `reporting_timezone`. IANA name (e.g.
  # "America/Mexico_City") is what `Account#validate_reporting_timezone`
  # checks against and what the reporting layer feeds to
  # `Time.use_zone`. Includes a blank option so super-admins can clear
  # the override (account falls back to UTC for aggregations).
  reporting_timezone_collection = [['(use server default — UTC)', '']] +
                                  ActiveSupport::TimeZone.all.map { |tz| [tz.to_s, tz.tzinfo.name] }

  ATTRIBUTE_TYPES = {
    id: Field::Number.with_options(searchable: true),
    name: Field::String.with_options(searchable: true),
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
    users: CountField,
    conversations: CountField,
    locale: Field::Select.with_options(collection: LANGUAGES_CONFIG.map { |_x, y| y[:iso_639_1_code] }),
    # Labels come from AccountStatus, where Super Admin also edits what each
    # status tells the n8n secretary.
    status: Field::Select.with_options(collection: lambda { |_field|
      labels = AccountStatus.pluck(:status, :label).to_h
      Account.statuses.keys.map { |key| [labels[key] || key.humanize, key] }
    }),
    environment: EnvironmentField.with_options(collection: [%w[Test test], %w[Production production]]),
    average_ticket: Field::Number.with_options(decimals: 2, step: 0.01),
    # Who answers for the clinic, from the Supabase `cliente` table. Required
    # when the account is created here.
    name_owner: RequiredOnCreateStringField,
    phone_contact: RequiredOnCreateStringField,
    email_contact: RequiredOnCreateEmailField,
    # Who also gets the overdue notices (Billing::NoticeRecipients), from the
    # contract form or set here.
    billing_contact_name: Field::String,
    billing_contact_phone: Field::String,
    billing_contact_email: Field::Email,
    # Integration key from the Supabase `cliente` table (n8n and the Dashboard).
    guid: Field::String,
    # The ERP the clinic schedules in, with a shortcut to its integration.
    erp_source_id: ErpSourceField,
    # `searchable: false` is required: `reporting_timezone` is a
    # `store_accessor :settings, :reporting_timezone` on the jsonb
    # `settings` column, NOT a real DB column. Administrate's Field::Select
    # is `searchable?` by default, so the auto-generated search SQL tries
    # `LOWER(CAST(accounts.reporting_timezone AS CHAR(256)))` and Postgres
    # 500s with "column accounts.reporting_timezone does not exist".
    reporting_timezone: Field::Select.with_options(collection: reporting_timezone_collection, include_blank: false, searchable: false),
    auris_settings: AurisAccountSettingsField,
    auris_menus: AurisAccountMenusField,
    clinic_plan_limits: ClinicPlanLimitsField,
    account_secretary: SecretaryField,
    # Lives in `settings.follow_up`, not a column: kept out of the search SQL.
    follow_up: AccountFollowUpField.with_options(searchable: false),
    # Lives in `settings.ai_config`, not a column: kept out of the search SQL.
    ai_config: AccountAiConfigField.with_options(searchable: false),
    funnel_enabled: Field::Boolean,
    ai_status_uses_attribute: Field::Boolean,
    # Read through `account_secretary`, not a column: `searchable: false`
    # keeps it out of the search SQL (same reason as reporting_timezone).
    secretary_version_name: Field::String.with_options(searchable: false),
    ai_model_label: Field::String.with_options(searchable: false),
    inbox_view_menu_enabled: Field::Boolean,
    help_center_menu_enabled: Field::Boolean,
    campaigns_live_chat_menu_enabled: Field::Boolean,
    campaigns_sms_menu_enabled: Field::Boolean,
    settings_macros_menu_enabled: Field::Boolean,
    account_users: Field::HasMany,
    account_prompts: AccountPromptsField,
    account_ai_assistant: AccountAiAssistantField,
    secretary_special_scenarios: SecretarySpecialScenariosField,
    account_integrations: AccountIntegrationsField,
    account_auris_configs: AccountAurisConfigsField,
    custom_attributes: Field::String
  }.merge(enterprise_attribute_types).freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    name
    locale
    users
    conversations
    status
    environment
    funnel_enabled
    ai_status_uses_attribute
    secretary_version_name
    ai_model_label
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  enterprise_show_page_attributes = if ChatwootApp.enterprise?
                                      attrs = %i[custom_attributes limits]
                                      attrs << :manually_managed_features if ChatwootApp.chatwoot_cloud?
                                      attrs << :all_features
                                      attrs
                                    else
                                      []
                                    end
  SHOW_PAGE_ATTRIBUTES = (%i[
    id
    name
    created_at
    updated_at
    locale
    status
    environment
    name_owner
    phone_contact
    email_contact
    billing_contact_name
    billing_contact_phone
    billing_contact_email
    guid
    average_ticket
    erp_source_id
    reporting_timezone
    auris_settings
    auris_menus
    clinic_plan_limits
    follow_up
    ai_config
    account_prompts
    account_ai_assistant
    secretary_special_scenarios
    account_integrations
    account_auris_configs
    conversations
    account_users
  ] + enterprise_show_page_attributes).freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  enterprise_form_attributes = if ChatwootApp.enterprise?
                                 attrs = %i[limits]
                                 attrs << :manually_managed_features if ChatwootApp.chatwoot_cloud?
                                 attrs << :all_features
                                 attrs
                               else
                                 []
                               end
  FORM_ATTRIBUTES = (%i[
    name
    locale
    status
    environment
    name_owner
    phone_contact
    email_contact
    billing_contact_name
    billing_contact_phone
    billing_contact_email
    guid
    average_ticket
    erp_source_id
    reporting_timezone
    auris_settings
    auris_menus
    clinic_plan_limits
    account_secretary
    follow_up
    ai_config
  ] + enterprise_form_attributes).freeze

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an option to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = {
    active: ->(resources) { resources.where(status: :active) },
    suspended: ->(resources) { resources.where(status: :suspended) },
    payment_pending: ->(resources) { resources.where(status: :payment_pending) },
    ai_disabled: ->(resources) { resources.where(status: %i[ai_disabled ai_disabled_with_message]) },
    recent: ->(resources) { resources.where('created_at > ?', 30.days.ago) },
    marked_for_deletion: ->(resources) { resources.where("custom_attributes->>'marked_for_deletion_at' IS NOT NULL") },
    # `secretaria:<version id>` or `secretaria:nenhuma`; set by the
    # "Versão da secretária" picker above the grid.
    secretaria: lambda { |resources, version_id|
      with_version = AccountSecretary.where.not(secretary_version_id: nil)
      next resources.where.not(id: with_version.select(:account_id)) if version_id == 'nenhuma'

      with_version = with_version.where(secretary_version_id: version_id) if version_id.present?
      resources.where(id: with_version.select(:account_id))
    },
    # `provedor:<ai provider id>` and `llm:<ai model id>` (or `llm:nenhum`);
    # set by the provider and LLM pickers above the grid.
    provedor: lambda { |resources, provider_id|
      resources.where(id: AccountSecretary.joins(:ai_model).where(ai_models: { ai_provider_id: provider_id }).select(:account_id))
    },
    llm: lambda { |resources, model_id|
      with_model = AccountSecretary.where.not(ai_model_id: nil)
      next resources.where.not(id: with_model.select(:account_id)) if model_id == 'nenhum'

      resources.where(id: with_model.where(ai_model_id: model_id).select(:account_id))
    }
  }.freeze

  # Overwrite this method to customize how accounts are displayed
  # across all pages of the admin dashboard.
  #
  def display_resource(account)
    "##{account.id} #{account.name}"
  end

  # We do not use the action parameter but we still need to define it
  # to prevent an error from being raised (wrong number of arguments)
  # Reference: https://github.com/thoughtbot/administrate/pull/2356/files#diff-4e220b661b88f9a19ac527c50d6f1577ef6ab7b0bed2bfdf048e22e6bfa74a05R204
  def permitted_attributes(action)
    # `reporting_timezone` lives in `accounts.settings` (jsonb) via
    # `store_accessor`, so it isn't in `column_names` and Administrate's
    # default permitted-attributes derivation skips it. Add it
    # explicitly so the FORM_ATTRIBUTES select round-trips on submit.
    attrs = super + [:reporting_timezone, { limits: {} }]

    # Add manually_managed_features to permitted attributes only for Chatwoot Cloud
    attrs << { manually_managed_features: [] } if ChatwootApp.chatwoot_cloud?

    attrs
  end
end
