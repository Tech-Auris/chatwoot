# Configurações › Clínica › Unidades, once the account was migrated off the Dashboard
# (`internal_onboarding_migrated`), on every plan. Every member reads; administrators and managers edit.
class ClinicUnitPolicy < ApplicationPolicy
  def index?
    @account.internal_onboarding_migrated?
  end

  def show?
    index?
  end

  %i[create? update?].each do |action|
    define_method(action) { index? && (@account_user.administrator? || @account_user.manager?) }
  end
end
