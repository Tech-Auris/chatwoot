# The clinic's guided setup ("Cadastro guiado"): administrators and managers.
class ClinicSetupPolicy < ApplicationPolicy
  def show?
    @account_user.administrator? || @account_user.manager?
  end

  def update?
    show?
  end

  def complete?
    show?
  end
end
