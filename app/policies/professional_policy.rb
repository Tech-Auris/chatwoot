# Configurações › Clínica › Profissionais, like the units (ClinicUnitPolicy): every member reads
# once the account was migrated off the Dashboard; administrators and managers edit.
# Giving or removing the professional's login (Acesso tab) is for administrators, on the Padrão plan.
class ProfessionalPolicy < ClinicUnitPolicy
  def access?
    index? && @account_user.administrator? && @account.erp_enabled?
  end
end
