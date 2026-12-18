# `transferir_conversa`: assigns a conversation to a person of the account.
class VirtualClinic::WriteActions::TransferConversation < VirtualClinic::WriteActions::Base
  def self.fields
    CONVERSATION.merge('agente_id' => { 'type' => 'integer', 'description' => 'O id da pessoa da equipe (veja agents_list).' })
  end

  def self.description
    'Propõe transferir uma conversa para uma pessoa da equipe. Só é feito depois que a pessoa aprovar no cartão.'
  end

  def problem
    super || (I18n.t('virtual_clinic.write_actions.errors.agent') if assignee.nil?)
  end

  def summary
    I18n.t('virtual_clinic.write_actions.summary.transfer', name: assignee&.available_name.to_s)
  end

  def execute!(_user)
    Conversations::AssignmentService.new(conversation: conversation, assignee_id: assignee.id).perform
  end

  private

  def assignee
    account.users.find_by(id: params['agente_id'])
  end
end
