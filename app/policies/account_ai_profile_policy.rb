# Configurações › Clínica › Assistente IA: read-only for every member once the account was migrated
# off the Dashboard. Only the Auris team edits it, in Super Admin, except the secretary's name, which
# administrators and managers change there too (Clinic::SecretaryName).
class AccountAiProfilePolicy < ApplicationPolicy
  def show?
    @account.internal_onboarding_migrated?
  end

  def update?
    show? && (@account_user.administrator? || @account_user.manager?)
  end
end
