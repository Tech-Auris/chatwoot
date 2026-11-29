class UserPolicy < ApplicationPolicy
  def index?
    true
  end

  def create?
    admin_or_manager?
  end

  def update?
    admin_or_manager? && manageable_record?
  end

  def destroy?
    update?
  end

  def memberships?
    update?
  end

  def bulk_create?
    @account_user.administrator?
  end

  private

  def admin_or_manager?
    @account_user.administrator? || @account_user.manager?
  end

  # A manager handles agents and managers, never an administrator.
  def manageable_record?
    return true if @account_user.administrator? || !record.is_a?(User)

    !record.account_users.find_by(account_id: account.id)&.administrator?
  end
end
