# Configurações › Visão geral da clínica and the "Cadastro essencial" pill: the readiness score
# (Clinic::Readiness), the tools the AI has and the latest changes to the clinic's data. Only for
# accounts migrated off the Dashboard; any other account gets a 404.
class Api::V1::Accounts::ClinicReadinessController < Api::V1::Accounts::BaseController
  RECENT_CHANGES_LIMIT = 8
  RECENT_CHANGES_PERIOD = 30.days
  CLINIC_RECORDS = %w[
    AccountAiProfile AccountAiTool ClinicUnit ClinicUnit::BusinessHour ClinicUnit::Differential ClinicInsurer ClinicInsurancePlan
    ClinicInsurerProcedureExclusion
    ClinicPriceTable ClinicPrivatePaymentMethod ClinicProcedureCategory ClinicProcedure Professional ProfessionalUnit
    ProfessionalSchedule ProfessionalPrice
  ].freeze

  def show
    raise ActiveRecord::RecordNotFound unless Current.account.internal_onboarding_migrated?

    authorize(:clinic_readiness)
    @readiness = Clinic::Readiness.new(Current.account).as_json
    @profile = Current.account.account_ai_profile
    @tools = Current.account.account_ai_tools.where(enabled: true).joins(:ai_tool).merge(AiTool.active).includes(:ai_tool).order('ai_tools.name')
    @recent_changes = ActivityLog.where(account_id: Current.account.id, auditable_type: CLINIC_RECORDS)
                                 .where(created_at: RECENT_CHANGES_PERIOD.ago..).recent_first.limit(RECENT_CHANGES_LIMIT)
  end
end
