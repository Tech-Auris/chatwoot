# Feedback tickets — agents, managers, and administrators of the ticket's
# account can open one. Reading follows the "manager sees everything, agent
# sees own" split the operator asked for; an agent holding `tickets.approve`
# sees everything too, since they review the team's tickets.
class TicketPolicy < ApplicationPolicy
  def create?
    account_member?
  end

  def index?
    account_member?
  end

  # A specific ticket is visible when either the requester sees the whole
  # account (manager, administrator, approver) or they are the agent who
  # opened it. An agent viewing another agent's ticket returns 404, not 403 —
  # we do not leak the existence of a cross-agent ticket.
  def show?
    return false unless account_member?
    return true if sees_all?

    record.user_id == user.id
  end

  # Adding comments: same as show, except that while the account requires
  # approval only approvers may add information — otherwise a comment would
  # be a shortcut around the approval.
  def add_comment?
    show? && (!approval_required? || approver?)
  end

  # Approvers edit the texts of a pending ticket, approve it or reject it.
  def update?
    account_member? && approver? && record.approval_pending?
  end

  def approve?
    update?
  end

  def reject?
    update?
  end

  # Pundit resolves this whenever a controller calls `policy_scope(Ticket)`
  # (Meus Tickets index) — narrow the visible set based on role.
  class Scope < Scope
    def resolve
      base = scope.where(account_id: account.id)
      return base if account_user&.administrator? || account_user&.manager?
      return base if FeatureAccess.new(account).allows?(account_user, 'tickets.approve')

      base.where(user_id: user.id)
    end
  end

  private

  def account_member?
    return false if account_user.blank?

    account_user.administrator? || account_user.manager? || account_user.agent?
  end

  def sees_all?
    account_user.administrator? || account_user.manager? || approver?
  end

  def approver?
    FeatureAccess.new(account).allows?(account_user, 'tickets.approve')
  end

  def approval_required?
    ActiveModel::Type::Boolean.new.cast(account.ticket_approval_required)
  end
end
