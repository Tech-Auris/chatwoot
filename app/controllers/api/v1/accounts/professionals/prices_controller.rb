# A professional's price lines (PPCP) in one unit (`?clinic_unit_id=`, required).
class Api::V1::Accounts::Professionals::PricesController < Api::V1::Accounts::BaseController
  FIELDS = %i[id clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id clinic_price_table_id price_state amount_cents notes active].freeze

  before_action :fetch_link
  before_action -> { authorize(@link.professional, action_name == 'index' ? :show? : :update?) }

  def index
    render json: { payload: @link.prices.order(:id).map { |price| price.slice(*FIELDS) } }
  end

  def create
    render json: { payload: @link.prices.create!(price_params).slice(*FIELDS) }
  end

  def update
    price = @link.prices.find(params[:id])
    price.update!(price_params)
    render json: { payload: price.slice(*FIELDS) }
  end

  private

  def fetch_link
    professional = Current.account.professionals.find(params[:professional_id])
    @link = professional.professional_units.find_by!(clinic_unit_id: params[:clinic_unit_id])
  end

  def price_params
    params.permit(*(FIELDS - [:id]))
  end
end
