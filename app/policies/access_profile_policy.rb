# Administrators and managers handle the access profiles of their own account. Nobody changes the
# profile they hold, which would be changing their own access: a manager without a profile follows
# the default "Gerente" profile, so only administrators edit it. Default profiles are never deleted.
class AccessProfilePolicy < ApplicationPolicy
  def index?
    admin_or_manager?
  end

  def show?
    index?
  end

  def catalog?
    index?
  end

  def create?
    admin_or_manager?
  end

  def update?
    admin_or_manager? && !own_profile? && !default_manager_profile_for_manager?
  end

  def destroy?
    update? && !(record.is_a?(AccessProfile) && record.default?)
  end

  private

  def admin_or_manager?
    @account_user.administrator? || @account_user.manager?
  end

  def default_manager_profile_for_manager?
    record.is_a?(AccessProfile) && record.default? && record.manager? && !@account_user.administrator?
  end

  def own_profile?
    record.is_a?(AccessProfile) && @account_user.access_profile_id == record.id
  end
end
