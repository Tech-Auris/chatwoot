class Conversations::PermissionFilterService
  attr_reader :conversations, :user, :account

  def initialize(conversations, user, account)
    @conversations = conversations
    @user = user
    @account = account
  end

  # The member's inboxes (every inbox for administrators, and for managers unless their profile takes
  # it away), narrowed by the assignee rules of their profile (Conversations::Visibility).
  def perform
    return accessible_conversations if account_user.nil?

    visibility = Conversations::Visibility.new(account_user)
    visibility.scope(visibility.all_inboxes? ? conversations : accessible_conversations)
  end

  private

  def accessible_conversations
    conversations.where(inbox: user.inboxes.where(account_id: account.id))
  end

  def account_user
    @account_user ||= AccountUser.find_by(account_id: account.id, user_id: user.id)
  end

  def user_role
    account_user&.role
  end
end

Conversations::PermissionFilterService.prepend_mod_with('Conversations::PermissionFilterService')
