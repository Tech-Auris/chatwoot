# Narrows a basic agent's conversation list to what the tabs they can still
# open show, when the account hides "Unassigned"/"All" from agents (see
# AccountAgentAssigneeTabs): their own conversations, plus the unassigned ones
# while only "All" is hidden. Administrators, managers, custom roles and the AI
# user are never restricted.
class Conversations::AgentAssigneeTabsFilterService
  attr_reader :conversations, :user, :account

  def initialize(conversations, user, account)
    @conversations = conversations
    @user = user
    @account = account
  end

  def perform
    return conversations unless restricted?
    return conversations.assigned_to(user) if account.hide_agent_unassigned_tab

    conversations.where(assignee_id: [user.id, nil])
  end

  private

  def restricted?
    return false unless account.hides_agent_assignee_tabs?
    return false if user.id == Conversation.ai_user_id

    account_user = account.account_users.find_by(user_id: user.id)
    account_user&.agent? && account_user.custom_role_id.blank?
  end
end
