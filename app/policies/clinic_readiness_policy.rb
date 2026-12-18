# Configurações › Visão geral da clínica: administrators and managers.
class ClinicReadinessPolicy < ApplicationPolicy
  def show?
    @account_user.administrator? || @account_user.manager?
  end
end
