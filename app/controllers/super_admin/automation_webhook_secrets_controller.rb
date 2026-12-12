class SuperAdmin::AutomationWebhookSecretsController < SuperAdmin::ApplicationController
  # rubocop:disable Rails/I18nLocaleTexts
  def create
    AutomationRules::WebhookSecret.regenerate!
    redirect_to super_admin_app_config_path(config: 'automations'),
                notice: 'Novo segredo gerado. Atualize o segredo nos fluxos do n8n chamados por automações e macros.'
  end
  # rubocop:enable Rails/I18nLocaleTexts
end
