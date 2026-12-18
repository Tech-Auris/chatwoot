class SuperAdmin::AccountsController < SuperAdmin::ApplicationController
  # A new account starts with the funnel on and reports in Brasília time —
  # how every Auris clinic works. Only the form's starting values: unticking
  # the funnel on the form still creates the account without it.
  NEW_ACCOUNT_DEFAULTS = { funnel_enabled: true, reporting_timezone: 'America/Sao_Paulo' }.freeze

  # The form also shows a fresh integration GUID (one per opening, never in the
  # constant) and the default escalation message in the AI setup.
  def new
    resource = new_resource(NEW_ACCOUNT_DEFAULTS.merge(guid: SecureRandom.uuid,
                                                       ai_config: { mensagem_de_escala_para_o_usuario: Account::DEFAULT_ESCALATION_MESSAGE }))
    authorize_resource(resource)
    render locals: { page: Administrate::Page::Form.new(dashboard, resource) }
  end

  # Administrate's create, saving in the :super_admin_create context too, so the
  # owner and contact typed on the form are required (see Account).
  def create
    resource = new_resource(resource_params)
    authorize_resource(resource)

    if resource.save(context: %i[create super_admin_create])
      yield(resource) if block_given?
      redirect_to(after_resource_created_path(resource), notice: translate_with_resource('create.success'))
    else
      render :new, locals: { page: Administrate::Page::Form.new(dashboard, resource) }, status: :unprocessable_entity
    end
  end

  # Overwrite any of the RESTful controller actions to implement custom behavior
  # For example, you may want to send an email after a foo is updated.
  #
  # The "Secretária" field posts outside the account params; it is saved
  # with the same button once the account itself saved.
  def update
    super
    save_secretary if response.redirect? && params[:secretary].present?
  rescue ActiveRecord::RecordInvalid => e
    flash[:alert] = e.record.errors.full_messages.to_sentence
  end

  # Override this method to specify custom lookup behavior.
  # This will be used to set the resource for the `show`, `edit`, and `update`
  # actions.
  #
  # def find_resource(param)
  #   Foo.find_by!(slug: param)
  # end

  # The result of this lookup will be available as `requested_resource`

  # Override this if you have certain roles that require a subset
  # this will be used to set the records shown on the `index` action.
  #
  # Preloads the secretary version and LLM shown in the grid columns.
  def scoped_resource
    super.includes(account_secretary: [:secretary_version, { ai_model: :ai_provider }])
  end

  # "Save and configure the integration" next to the ERP opens the account's
  # integration with the ERP it was just saved with.
  def after_resource_updated_path(account)
    return super unless params[:configure_integration].present? && account.erp_source_id

    configure_super_admin_account_integrations_path(account_id: account.id, erp_source_id: account.erp_source_id)
  end

  # Override `resource_params` if you want to transform the submitted
  # data before it's persisted. For example, the following would turn all
  # empty values into nil values. It uses other APIs such as `resource_class`
  # and `dashboard`:
  #
  def resource_params
    permitted_params = super
    permitted_params[:limits] = permitted_params[:limits].to_h.compact if permitted_params.key?(:limits)
    merge_clinic_plan_limits(permitted_params)
    permitted_params[:selected_feature_flags] = params[:enabled_features].keys.map(&:to_sym) if params[:enabled_features].present?
    merge_auris_settings(permitted_params)
    merge_auris_menus(permitted_params)
    merge_follow_up(permitted_params)
    merge_ai_config(permitted_params)
    permitted_params
  end

  # See https://administrate-prototype.herokuapp.com/customizing_controller_actions
  # for more information

  def seed
    Internal::SeedAccountJob.perform_later(requested_resource)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Account seeding triggered')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  def reset_cache
    requested_resource.reset_cache_keys
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Cache keys cleared')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  # Dashboard → Rails import of this clinic: `apply=true` writes, anything else is a dry-run
  # ("Simular / comparar"). Runs in the background; the report shows up on the account page.
  def dashboard_migration
    run = requested_resource.dashboard_migration_runs.create!(apply: params[:apply] == 'true', super_admin: current_super_admin)
    DashboardMigration::RunJob.perform_later(run)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource],
                  notice: 'Dashboard import started. Reload the page in a minute to see the report.')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  # Prod accounts don't get the `env_test` auto-provisioning of the
  # Simulador inbox, but QA / demo runs on them still benefit from one.
  # `ensure_simulator_inbox!` is idempotent — a second click on an account
  # that already has a live simulator inbox is a no-op.
  def provision_simulator_inbox
    account = requested_resource
    already_had = account.simulator_inbox_id.present? && Inbox.exists?(id: account.simulator_inbox_id)
    account.ensure_simulator_inbox!
    notice = already_had ? 'Simulador inbox already exists — no action taken.' : 'Simulador inbox provisioned.'
    redirect_back(fallback_location: [namespace, account], notice: notice)
  end

  def destroy
    account = Account.find(params[:id])

    DeleteObjectJob.perform_later(account) if account.present?
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Account deletion is in progress.')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  private

  # Maps the "Auris settings" grid checkboxes (rendered by
  # AurisAccountSettingsField) onto the boolean columns on the
  # `accounts` table that back them (and `settings` for the special scenarios flag).
  AURIS_SETTING_COLUMNS = {
    funnel_enabled: :funnel_enabled, ai_status_uses_attribute: :ai_status_uses_attribute, reopen_hands_to_ai: :reopen_hands_to_ai,
    multi_language_ai: :multi_language_ai, whatsapp_groups_enabled: :whatsapp_groups_enabled,
    allow_dynamic_special_scenario: :allow_dynamic_special_scenario, delayed_automations: :feature_delayed_automations,
    flow_builder: :feature_flow_builder, internal_onboarding_migrated: :internal_onboarding_migrated, erp_enabled: :erp_enabled
  }.freeze

  def merge_auris_settings(permitted_params)
    return if params[:auris_settings].blank?

    auris = params.require(:auris_settings).permit(*AURIS_SETTING_COLUMNS.keys)
    AURIS_SETTING_COLUMNS.each { |key, column| permitted_params[column] = auris[key] == '1' }
  end

  # The "Clinic plan limits" block (ClinicPlanLimitsField) into `limits`, keeping the other keys.
  # A blank value drops the key (the clinic screens then count 1).
  def merge_clinic_plan_limits(permitted_params)
    return if params[:clinic_plan_limits].blank?

    values = params.require(:clinic_plan_limits).permit(*ClinicPlanLimitsField::LIMITS.keys)
    limits = (permitted_params[:limits] || (params[:id] && requested_resource.limits) || {}).to_h.stringify_keys
    ClinicPlanLimitsField::LIMITS.each_key do |key|
      value = values[key].to_i
      value.positive? ? limits[key.to_s] = value : limits.delete(key.to_s)
    end
    permitted_params[:limits] = limits
  end

  # Saves the "Configuração da IA" block into `settings.ai_config` (see SuperAdmin::AccountSetup).
  def merge_ai_config(permitted_params)
    return if params[:ai_config].blank?

    ai_config = SuperAdmin::AccountSetup.ai_config(params.require(:ai_config), params[:id] && requested_resource.ai_config)
    permitted_params[:ai_config] = ai_config if ai_config
  end

  # Maps the "Auris menus" grid checkboxes (rendered by AurisAccountMenusField)
  # onto the two sidebar-visibility columns. Kept separate from the settings
  # writer so menu access stays an isolated concern: it doesn't ride along on
  # webhooks and a future Super Admin reshuffle can move it independently.
  def save_secretary
    attrs = params.require(:secretary).permit(:secretary_version_id, :simulator_version_id, :ai_model_id, inbox_ids: [])
    Secretary::AccountSetup.new(requested_resource).update!(
      secretary_version_id: attrs[:secretary_version_id], simulator_version_id: attrs[:simulator_version_id],
      ai_model_id: attrs[:ai_model_id], inbox_ids: attrs[:inbox_ids]
    )
  end

  def merge_auris_menus(permitted_params)
    return if params[:auris_menus].blank?

    menus = params.require(:auris_menus).permit(*AurisAccountMenusField::MENUS.keys)
    AurisAccountMenusField::MENUS.each_key { |key| permitted_params[key] = menus[key] == '1' }
  end

  # Maps the "Follow-up" block (rendered by AccountFollowUpField) onto
  # `settings.follow_up` (see SuperAdmin::AccountSetup).
  def merge_follow_up(permitted_params)
    return if params[:follow_up].blank?

    permitted_params[:follow_up] = SuperAdmin::AccountSetup.follow_up(params.require(:follow_up))
  end
end

SuperAdmin::AccountsController.prepend_mod_with('SuperAdmin::AccountsController')
