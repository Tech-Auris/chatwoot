class ActivityLogPolicy < ApplicationPolicy
  def index?
    admin_or_manager?
  end

  def show?
    admin_or_manager?
  end

  def export?
    admin_or_manager?
  end

  private

  def admin_or_manager?
    @account_user.administrator? || @account_user.manager?
  end
end
