class RetrospectivePolicy < ApplicationPolicy
  def show?
    @account_user.administrator? || @account_user.manager?
  end
end
