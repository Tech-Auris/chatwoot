# Which conversations a member sees, decided by FeatureAccess (role defaults and access profiles):
# the inboxes they reach and, among those, whose conversations ("Conversas" block of the profile).
# Conversations where the member was mentioned or takes part always stay visible.
#
# The lists (PermissionFilterService), the direct link (ConversationPolicy), the global search and
# the realtime events all ask here, so they never disagree. Administrators are never restricted, and
# neither is the AI user, whose FeatureAccess answer is always yes.
class Conversations::Visibility
  ASSIGNEE_RULES = %w[conversations.view_unassigned conversations.view_others conversations.view_ai].freeze

  INVOLVED_SQL = <<~SQL.squish.freeze
    conversations.id IN (SELECT conversation_id FROM mentions WHERE mentions.user_id = :me AND mentions.account_id = :account)
    OR conversations.id IN (SELECT conversation_id FROM conversation_participants
    WHERE conversation_participants.user_id = :me AND conversation_participants.account_id = :account)
  SQL

  attr_reader :account_user

  def initialize(account_user)
    @account_user = account_user
    @access = FeatureAccess.new(account_user.account)
  end

  def all_inboxes?
    account_user.administrator? || (account_user.manager? && allows?('conversations.all_inboxes'))
  end

  # Whether an assignee rule hides part of the conversations of the inboxes the member reaches.
  def restricted?
    @restricted = ASSIGNEE_RULES.any? { |rule| !allows?(rule) } unless defined?(@restricted)
    @restricted
  end

  # Whether the member sees less than their role alone would show.
  def narrowed?
    restricted? || (account_user.manager? && !all_inboxes?)
  end

  # Narrows a conversation relation (already limited to the member's inboxes) by the assignee rules.
  def scope(conversations)
    return conversations unless restricted?

    conversations.where(assignee_condition, me: account_user.user_id, ai: Conversation.ai_user_id, account: account_user.account_id)
  end

  def visible?(conversation)
    inbox_access?(conversation) && (!restricted? || assignee_visible?(conversation) || involved?(conversation))
  end

  private

  def allows?(capability)
    @access.allows?(account_user, capability)
  end

  def hide_ai?
    Conversation.ai_user_id.present? && !allows?('conversations.view_ai')
  end

  def assignee_condition
    clauses = ['conversations.assignee_id = :me', INVOLVED_SQL]
    clauses << 'conversations.assignee_id IS NULL' if allows?('conversations.view_unassigned')
    clauses << others_condition if allows?('conversations.view_others')
    "(#{clauses.join(' OR ')})"
  end

  def others_condition
    return 'conversations.assignee_id <> :me' unless hide_ai?

    '(conversations.assignee_id <> :me AND conversations.assignee_id <> :ai)'
  end

  def assignee_visible?(conversation)
    assignee_id = conversation.assignee_id
    return true if assignee_id == account_user.user_id
    return allows?('conversations.view_unassigned') if assignee_id.nil?

    allows?('conversations.view_others') && !(hide_ai? && assignee_id == Conversation.ai_user_id)
  end

  def involved?(conversation)
    conversation.mentions.exists?(user_id: account_user.user_id) ||
      conversation.conversation_participants.exists?(user_id: account_user.user_id)
  end

  def inbox_access?(conversation)
    return true if all_inboxes?

    user = account_user.user
    user.inboxes.where(account_id: account_user.account_id).exists?(id: conversation.inbox_id) ||
      (conversation.team_id.present? && user.teams.where(account_id: account_user.account_id).exists?(id: conversation.team_id))
  end
end
