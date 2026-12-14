# Every member of the account sees the Retrospectiva: managers, administrators and agents.
class RetrospectivePolicy < ApplicationPolicy
  def show?
    true
  end
end
