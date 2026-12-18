# Configurações › Clínica › Modelos do prontuário: like the units (ClinicUnitPolicy), on the Padrão plan only.
class ClinicalFormTemplatePolicy < ClinicUnitPolicy
  def index?
    super && @account.erp_enabled?
  end
end
