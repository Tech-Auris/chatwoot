class MessagePolicy < ApplicationPolicy
  # Deleting also revokes the message on the channel (WhatsApp "delete for everyone"),
  # so the account toggle is enforced here and not only in the UI.
  def destroy?
    return true unless account&.disable_agent_message_deletion

    agent_bot? || !basic_agent?
  end

  private

  def agent_bot?
    user.is_a?(AgentBot)
  end

  # Administrators, managers and custom roles keep deleting.
  def basic_agent?
    account_user.blank? || (account_user.agent? && account_user.custom_role_id.blank?)
  end
end

MessagePolicy.prepend_mod_with('MessagePolicy')
