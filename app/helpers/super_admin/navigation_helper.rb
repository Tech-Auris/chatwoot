module SuperAdmin::NavigationHelper
  def settings_open?
    params[:controller].in? %w[super_admin/settings super_admin/app_configs]
  end

  def settings_pages
    features = SuperAdmin::FeaturesHelper.available_features.select do |_feature, attrs|
      attrs['config_key'].present? && attrs['enabled']
    end

    # Add general at the beginning
    general_feature = [['general', { 'config_key' => 'general', 'name' => 'General' }]]

    general_feature + features.to_a
  end

  # What drives the AI secretary: its flow versions and the LLMs it can run on.
  def ai_open?
    params[:controller].in? %w[super_admin/secretary_versions super_admin/secretary_special_scenarios super_admin/secretary_resources
                               super_admin/secretary_confirmations super_admin/secretary_prompts super_admin/account_prompts
                               super_admin/auris_configs super_admin/account_auris_configs super_admin/ai_tools
                               super_admin/ai_providers super_admin/ai_models]
  end

  def ai_pages
    [
      { label: 'Secretary Versions', url: super_admin_secretary_versions_url },
      { label: 'Special Scenarios', url: super_admin_secretary_special_scenarios_url },
      { label: 'Resources', url: super_admin_secretary_resources_url },
      { label: 'Confirmations', url: super_admin_secretary_confirmations_url },
      { label: 'Base Prompt', url: super_admin_secretary_prompts_url },
      { label: 'Prompts', url: super_admin_account_prompts_url },
      { label: 'AI Configs', url: super_admin_auris_configs_url },
      { label: 'AI Tools', url: super_admin_ai_tools_url },
      { label: 'Providers', url: super_admin_ai_providers_url },
      { label: 'LLMs', url: super_admin_ai_models_url }
    ]
  end

  def reports_open?
    params[:controller] == 'super_admin/instance_statuses'
  end

  def reports_pages
    [
      { label: 'Instance Health', url: super_admin_instance_status_url }
    ]
  end

  # How the operation is doing and what it has on record — neither a sales nor a
  # finance matter, which is why they sit on their own.
  def operations_open?
    params[:controller].in? %w[super_admin/reports/health_score super_admin/reports/inbox_status super_admin/reports/follow_up_audit
                               super_admin/terms_acceptances super_admin/terms_acceptance_requests
                               super_admin/login_events super_admin/api_activity_logs
                               super_admin/account_statuses super_admin/funnel_stages super_admin/loss_reasons
                               super_admin/procedure_category_kinds]
  end

  def operations_pages
    terms = { label: 'Terms of use', url: super_admin_terms_acceptances_url }
    terms_campaigns = { label: 'Terms campaigns', url: super_admin_terms_acceptance_requests_url }
    # A restricted console reaches the terms audit and nothing else here.
    return [terms] if current_super_admin&.restricted?

    [
      { label: 'Health Score', url: super_admin_reports_health_score_url },
      { label: 'Inbox status', url: super_admin_reports_inbox_status_url },
      { label: 'Auditoria de FUP', url: super_admin_reports_follow_up_audit_url },
      terms,
      terms_campaigns,
      { label: 'Login events', url: super_admin_login_events_url },
      { label: 'Alterações via API', url: super_admin_api_activity_logs_url },
      { label: 'Account statuses', url: super_admin_account_statuses_url },
      { label: 'Funnel Stages', url: super_admin_funnel_stages_url },
      { label: 'Loss Reasons', url: super_admin_loss_reasons_url },
      { label: 'Procedure Category', url: super_admin_procedure_category_kinds_url }
    ]
  end

  def commercial_open?
    params[:controller].start_with?('super_admin/commercial/')
  end

  def commercial_pages
    [
      { label: 'Plan builder', url: super_admin_commercial_quotes_url },
      { label: 'Reservations', url: super_admin_commercial_reservations_url },
      { label: 'Descontos', url: super_admin_commercial_discounts_url },
      { label: 'Ofertas para clientes', url: super_admin_commercial_offers_url },
      { label: 'Contrato', url: super_admin_commercial_contract_url }
    ]
  end

  def financial_open?
    params[:controller].start_with?('super_admin/financial/')
  end

  def financial_pages
    [
      { label: 'Products', url: super_admin_financial_products_url },
      { label: 'Customer links', url: super_admin_financial_customer_links_url },
      { label: 'Subscriptions', url: super_admin_financial_subscriptions_url },
      { label: 'Invoices', url: super_admin_financial_invoices_url },
      { label: 'Renovações', url: super_admin_financial_pix_renewals_url },
      { label: 'Coupons', url: super_admin_financial_coupons_url },
      { label: 'Token billing', url: super_admin_financial_token_billings_url },
      { label: 'Reajuste do mensal', url: super_admin_financial_price_adjustments_url }
    ]
  end
end
