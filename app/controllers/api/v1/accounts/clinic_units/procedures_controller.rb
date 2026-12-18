# The unit's procedures, filtered with `?active=true` and `?category_id=`.
class Api::V1::Accounts::ClinicUnits::ProceduresController < Api::V1::Accounts::ClinicUnits::BaseController
  FIELDS = %i[
    id clinic_procedure_category_id name integration_code tuss_code duration_minutes price_state base_price_cents price_note
    description notes patient_guidance requires_specific_professional ai_bookable active integration_name
  ].freeze

  def index
    procedures = filter_active(@unit.procedures)
    procedures = procedures.where(clinic_procedure_category_id: params[:category_id]) if params[:category_id].present?
    render json: { payload: procedures.map { |procedure| procedure.slice(*FIELDS) } }
  end

  def create
    render json: { payload: @unit.procedures.create!(procedure_params).slice(*FIELDS) }
  end

  def update
    procedure = @unit.procedures.find(params[:id])
    procedure.update!(procedure_params)
    render json: { payload: procedure.slice(*FIELDS) }
  end

  private

  def procedure_params
    params.permit(*(FIELDS - %i[id integration_name]))
  end
end
