# Any member of the account may register interest in the Prontuário Auris.
class PlanUpgradeEventPolicy < ApplicationPolicy
  def create?
    account_user.present?
  end
end
