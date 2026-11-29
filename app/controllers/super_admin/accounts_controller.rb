class SuperAdmin::AccountsController < SuperAdmin::ApplicationController
  # A new account starts with the funnel on and reports in Brasília time —
  # how every Auris clinic works. Only the form's starting values: unticking
  # the funnel on the form still creates the account without it.
  NEW_ACCOUNT_DEFAULTS = { funnel_enabled: true, reporting_timezone: 'America/Sao_Paulo' }.freeze

  def new
    resource = new_resource(NEW_ACCOUNT_DEFAULTS)
    authorize_resource(resource)
    render locals: { page: Administrate::Page::Form.new(dashboard, resource) }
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
    permitted_params[:limits] = permitted_params[:limits].to_h.compact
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
  def merge_auris_settings(permitted_params)
    return if params[:auris_settings].blank?

    auris = params.require(:auris_settings).permit(:funnel_enabled, :ai_status_uses_attribute, :reopen_hands_to_ai, :multi_language_ai,
                                                   :whatsapp_groups_enabled, :allow_dynamic_special_scenario, :delayed_automations,
                                                   :flow_builder)
    permitted_params[:funnel_enabled] = auris[:funnel_enabled] == '1'
    permitted_params[:ai_status_uses_attribute] = auris[:ai_status_uses_attribute] == '1'
    permitted_params[:reopen_hands_to_ai] = auris[:reopen_hands_to_ai] == '1'
    permitted_params[:multi_language_ai] = auris[:multi_language_ai] == '1'
    permitted_params[:whatsapp_groups_enabled] = auris[:whatsapp_groups_enabled] == '1'
    permitted_params[:allow_dynamic_special_scenario] = auris[:allow_dynamic_special_scenario] == '1'
    permitted_params[:feature_delayed_automations] = auris[:delayed_automations] == '1'
    permitted_params[:feature_flow_builder] = auris[:flow_builder] == '1'
  end

  # Saves the "Configuração da IA" block into `settings.ai_config`. An account
  # without it saved with every input blank or at its default stays without it,
  # so n8n keeps reading Supabase for it.
  def merge_ai_config(permitted_params)
    return if params[:ai_config].blank?

    ai_config = params.require(:ai_config).permit(*Account::AI_CONFIG_FIELDS.keys, mensagens_fixas: [])
    stored = params[:id] && requested_resource.ai_config
    return if stored.nil? && Account.cast_ai_config(ai_config) == Account.cast_ai_config({})

    permitted_params[:ai_config] = ai_config.to_h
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

    menus = params.require(:auris_menus).permit(
      :inbox_view_menu_enabled,
      :help_center_menu_enabled,
      :campaigns_live_chat_menu_enabled,
      :campaigns_sms_menu_enabled,
      :settings_macros_menu_enabled,
      :virtual_clinic_enabled,
      :erp_menu_enabled
    )
    permitted_params[:inbox_view_menu_enabled] = menus[:inbox_view_menu_enabled] == '1'
    permitted_params[:help_center_menu_enabled] = menus[:help_center_menu_enabled] == '1'
    permitted_params[:campaigns_live_chat_menu_enabled] = menus[:campaigns_live_chat_menu_enabled] == '1'
    permitted_params[:campaigns_sms_menu_enabled] = menus[:campaigns_sms_menu_enabled] == '1'
    permitted_params[:settings_macros_menu_enabled] = menus[:settings_macros_menu_enabled] == '1'
    permitted_params[:virtual_clinic_enabled] = menus[:virtual_clinic_enabled] == '1'
    permitted_params[:erp_menu_enabled] = menus[:erp_menu_enabled] == '1'
  end

  # Maps the "Follow-up" block (rendered by AccountFollowUpField) onto
  # `settings.follow_up`. Blank FUP inputs are dropped.
  def merge_follow_up(permitted_params)
    return if params[:follow_up].blank?

    follow_up = params.require(:follow_up).permit(steps: [], end_flow: %i[enabled wait_minutes summary_message escalation_message])
    end_flow = follow_up[:end_flow] || {}
    permitted_params[:follow_up] = {
      steps: Array(follow_up[:steps]).compact_blank.map(&:to_i),
      end_flow: {
        enabled: end_flow[:enabled] == '1',
        wait_minutes: end_flow[:wait_minutes].presence&.to_i,
        summary_message: end_flow[:summary_message].presence,
        escalation_message: end_flow[:escalation_message].presence
      }
    }
  end
end

SuperAdmin::AccountsController.prepend_mod_with('SuperAdmin::AccountsController')
