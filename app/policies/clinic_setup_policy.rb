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

  def catalog?
    show?
  end

  def update_insurers?
    show?
  end

  def update_procedures?
    show?
  end

  def save_professional?
    show?
  end
end
