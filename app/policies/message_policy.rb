class MessagePolicy < ApplicationPolicy
  # Deleting also revokes the message on the channel (WhatsApp "delete for everyone"), so it is
  # decided here and not only in the UI: the member's access profile, whose agent default follows
  # the account toggle (Settings > Account). Bots and Enterprise custom roles keep deleting.
  def destroy?
    return true if user.is_a?(AgentBot) || account_user&.custom_role_id.present?

    FeatureAccess.new(account).allows?(account_user, 'messages.delete')
  end
end

MessagePolicy.prepend_mod_with('MessagePolicy')
