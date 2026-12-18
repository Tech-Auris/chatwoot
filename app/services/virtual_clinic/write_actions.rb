# The write actions an AI teammate may ask for (T10, Padrão plan). None of
# them runs from the model: it only proposes (VirtualClinic::ProposeActionTool)
# and VirtualClinic::PendingActionApproval runs it once a person approves.
# They call the account's own services; the MCP Auris stays read-only.
module VirtualClinic::WriteActions
  ALL = {
    'agendar_mensagem' => 'VirtualClinic::WriteActions::ScheduleMessage',
    'criar_follow_up' => 'VirtualClinic::WriteActions::FollowUp',
    'adicionar_etiqueta' => 'VirtualClinic::WriteActions::AddLabel',
    'mover_no_funil' => 'VirtualClinic::WriteActions::MoveInFunnel',
    'transferir_conversa' => 'VirtualClinic::WriteActions::TransferConversation'
  }.freeze

  def self.keys
    ALL.keys
  end

  def self.klass(key)
    ALL.fetch(key.to_s).constantize
  end

  def self.build(key, account, params)
    klass(key).new(account, params)
  end
end
