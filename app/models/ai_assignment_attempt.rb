# == Schema Information
#
# Table name: ai_assignment_attempts
#
#  id                :bigint           not null, primary key
#  online_user_ids   :bigint           default([]), not null, is an Array
#  eligible_user_ids :bigint           is an Array
#  reason            :integer          default(0), not null
#  created_at        :datetime         not null
#  account_id        :bigint           not null
#  agent_assigned_id :bigint
#  conversation_id   :bigint           not null
#  team_id           :bigint           not null
#  triggered_by_id   :bigint           not null
#
# Indexes
#
#  index_ai_assignment_attempts_on_account_id_and_created_at  (account_id,created_at)
#  index_ai_assignment_attempts_on_agent_assigned_id          (agent_assigned_id)
#  index_ai_assignment_attempts_on_conversation_id            (conversation_id)
#  index_ai_assignment_attempts_on_online_user_ids            (online_user_ids) USING gin
#  index_ai_assignment_attempts_on_team_id                    (team_id)
#
# Foreign Keys
#
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => cascade
#
class AiAssignmentAttempt < ApplicationRecord
  # Detection rule for "this assignment came from the IA". The n8n flow
  # POSTs `/conversations/:id/assignments` using the Chatwoot API
  # credential of a user whose name carries "Auris" (e.g. "IA | Auris").
  # Manual assignments by a human agent leave `Current.user` set to that
  # human and won't match — that's by design: this audit measures the IA
  # flow only.
  IA_USER_NAME_PATTERN = /Auris/i

  belongs_to :conversation
  belongs_to :account
  belongs_to :team
  belongs_to :agent_assigned, class_name: 'User', optional: true
  belongs_to :triggered_by, class_name: 'User'

  # `ai`: the AI handed the conversation to the team. `schedule`: a patient
  # wrote in the inbox's "Horário da IA desligada" (Conversations::AiAutoOffService).
  enum :reason, { ai: 0, schedule: 1 }, prefix: true

  scope :for_account, ->(account_id) { where(account_id: account_id) }
  scope :for_inbox, lambda { |inbox_id|
    joins(:conversation).where(conversations: { inbox_id: inbox_id })
  }

  def self.ia_driven_user?(user)
    return false if user.nil?

    user.name.to_s.match?(IA_USER_NAME_PATTERN)
  end

  # Records an attempt for the given conversation. Both the team.changed
  # listener and the AssignmentsController use this so the audit stays
  # consistent whether the assignment came from the natural
  # `team_id_changed?` path or from the controller's fallback that fires
  # even when the team was already set on the conversation.
  #
  # `triggered_by` defaults to `Current.user`; callers running outside a
  # request (specs, jobs) should pass it explicitly.
  def self.record_for(conversation, triggered_by: Current.user, reason: :ai)
    return if conversation.nil? || conversation.team_id.blank?
    return unless ia_driven_user?(triggered_by)

    statuses = OnlineStatusTracker.get_available_users(conversation.account_id)
    create!(
      reason: reason,
      conversation: conversation,
      account_id: conversation.account_id,
      team: conversation.team,
      agent_assigned_id: conversation.assignee_id,
      triggered_by: triggered_by,
      online_user_ids: online_team_member_ids_for(conversation, statuses),
      eligible_user_ids: eligible_user_ids_for(conversation, statuses)
    )
  rescue StandardError => e
    Rails.logger.warn("[AiAssignmentAttempt] failed to record for conversation=#{conversation&.id}: #{e.class}: #{e.message}")
    nil
  end

  # "Active in the team" means anyone with a live heartbeat in Chatwoot
  # (`online` or `busy`) AND a member of the target team: who the clinic sees
  # as around. Whether they could actually get the conversation is
  # `eligible_user_ids`.
  ACTIVE_STATUSES = %w[online busy].freeze

  def self.online_team_member_ids_for(conversation, statuses)
    team_member_ids = conversation.team.members.ids
    available = statuses.select { |_, status| ACTIVE_STATUSES.include?(status) }.keys.map(&:to_i)
    available & team_member_ids
  end

  # Who the auto-assigner could pick, by its own rule
  # (AssignmentHandler#find_assignee_from_team): team member AND agent of the
  # inbox with capacity left, `online` only unless the team also assigns to
  # offline members.
  def self.eligible_user_ids_for(conversation, statuses)
    team = conversation.team
    pool = conversation.inbox.member_ids_with_assignment_capacity & team.members.ids
    return pool if team.auto_assign_include_offline?

    pool & statuses.select { |_, status| status == 'online' }.keys.map(&:to_i)
  end

  # Categorises the attempt for the "IA → Humano" report. `eligible_user_ids`
  # is nil on attempts recorded before it existed: those keep the old rule.
  def status_tag
    return 'assigned_via_team'   if agent_assigned_id.present? && online_user_ids.include?(agent_assigned_id)
    return 'assigned_via_team_offline' if agent_assigned_id.present?
    return 'failed_no_online'    if online_user_ids.empty?
    return 'failed_not_eligible' if eligible_user_ids == []

    'failed_with_online'
  end
end
