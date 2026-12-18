# Checks a WhatsApp campaign's template variables when it is saved: each one
# must be filled, and every Liquid token in it must exist ({{contact.name}},
# never {{contact_nome}}). An unknown token renders as empty text for every
# contact, so the whole campaign would be refused by Meta (#132000).
class Whatsapp::CampaignTemplateVariablesValidator
  DROPS = { 'contact' => ContactDrop, 'agent' => UserDrop, 'inbox' => InboxDrop, 'account' => AccountDrop }.freeze
  TOKEN = /\{\{\s*([^}|]*?)\s*(?:\|[^}]*)?\}\}/
  MEDIA_KEYS = %w[media_url media_type media_name].freeze

  pattr_initialize [:template, :template_params!]

  def errors
    entries.flat_map do |key, value|
      next [I18n.t('errors.campaigns.template_variable_blank', variable: key)] if value.blank?

      value.to_s.scan(TOKEN).flatten.reject { |token| known_token?(token) }.map do |token|
        I18n.t('errors.campaigns.template_variable_unknown', variable: key, token: "{{#{token}}}")
      end
    end
  end

  private

  # The variables the template declares; without a synced template, the ones
  # the campaign filled in.
  def entries
    declared = Whatsapp::TemplateVariables.declared(template)
    Whatsapp::TemplateVariables::SECTIONS.flat_map do |section|
      values = processed_params[section].is_a?(Hash) ? processed_params[section] : {}
      keys = declared[section] || (values.keys - MEDIA_KEYS)
      keys.map { |key| [key, values[key]] }
    end
  end

  # Legacy flat params ({ 'nome' => 'x' }) are read as the body, like the send does.
  def processed_params
    @processed_params ||= begin
      params = Whatsapp::TemplateParameterConverterService.new(template_params.deep_dup, template).normalize_to_enhanced['processed_params']
      params.is_a?(Hash) ? params : {}
    end
  end

  def known_token?(token)
    root, method = token.split('.')
    drop = DROPS[root]
    return false if drop.nil? || method.blank?

    method == 'custom_attribute' || drop.invokable?(method)
  end
end
