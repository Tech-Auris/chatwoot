class ConversationPolicy < ApplicationPolicy
  def index?
    true
  end

  def destroy?
    administrator?
  end

  # Starting a conversation follows the member's access profile. Bots, the AI user and
  # integrations (n8n) keep creating them; replying to an existing one is not affected.
  def create?
    return true unless user.is_a?(User)

    FeatureAccess.new(account).allows?(account_user, 'conversations.create')
  end

  # Inbox or team access plus the assignee rules of the member's profile, the same criteria as the
  # conversation lists (Conversations::Visibility).
  def show?
    agent_bot? || (account_user.present? && Conversations::Visibility.new(account_user).visible?(record))
  end

  private

  def administrator?
    account_user&.administrator?
  end

  def agent_bot?
    user.is_a?(AgentBot)
  end

  def assigned_to_user?
    record.assignee_id == user.id
  end

  def participant?
    record.conversation_participants.exists?(user_id: user.id)
  end
end

ConversationPolicy.prepend_mod_with('ConversationPolicy')
