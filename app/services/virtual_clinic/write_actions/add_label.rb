# `adicionar_etiqueta`: one of the account's labels on a conversation.
class VirtualClinic::WriteActions::AddLabel < VirtualClinic::WriteActions::Base
  def self.fields
    CONVERSATION.merge('etiqueta' => { 'type' => 'string', 'description' => 'Uma etiqueta que já existe na conta.' })
  end

  def self.description
    'Propõe colocar uma etiqueta existente numa conversa. Só é feito depois que a pessoa aprovar no cartão.'
  end

  def problem
    super || (I18n.t('virtual_clinic.write_actions.errors.label') if label.nil?)
  end

  def summary
    I18n.t('virtual_clinic.write_actions.summary.add_label', label: params['etiqueta'].to_s)
  end

  def execute!(_user)
    conversation.add_labels([label.title])
  end

  private

  def label
    account.labels.find_by('LOWER(title) = ?', params['etiqueta'].to_s.strip.downcase)
  end
end
