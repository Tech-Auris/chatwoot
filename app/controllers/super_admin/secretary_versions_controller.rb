class SuperAdmin::SecretaryVersionsController < SuperAdmin::ApplicationController
  def scoped_resource
    resource_class.ordered
  end

  # rubocop:disable Rails/I18nLocaleTexts
  def regenerate_secret
    requested_resource.reset_secret!
    redirect_to [namespace, requested_resource], notice: 'Novo segredo gerado. Atualize o segredo desta versão no n8n.'
  end
  # rubocop:enable Rails/I18nLocaleTexts
end
