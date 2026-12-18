# Whether a member may talk to an AI teammate. Clara, Helena and Luciano
# follow the access profile (`ai_team.<persona>` in FeatureAccess); an agent
# the clinic created lists the base roles that may talk to it
# (`who_can_talk`), only on the Padrão plan. Administrators always may, and
# nobody talks to a teammate the clinic turned off.
module VirtualClinic::AgentAccess
  def self.allows?(account, account_user, key)
    return false if account_user.nil?

    persona = VirtualClinic::Persona.find!(key, account: account)
    return false unless persona.enabled?
    return FeatureAccess.new(account).allows?(account_user, "ai_team.#{key}") unless persona.clinic?

    VirtualClinic::Plan.standard?(account) && FeatureAccess.new(account).allows?(account_user, 'module.virtual_clinic') &&
      (account_user.administrator? || Array(persona.agent.who_can_talk).include?(account_user.role))
  end
end
