# The unit's insurers with their plans, saved together. A plan keeps its id across saves (the
# professionals' prices point at it), so the form sends `plans` with the ids it got.
class Api::V1::Accounts::ClinicUnits::InsurersController < Api::V1::Accounts::ClinicUnits::BaseController
  before_action :fetch_insurer, only: %i[show update]

  def index
    @insurers = filter_active(@unit.insurers).includes(:plans)
  end

  def show; end

  def create
    @insurer = @unit.insurers.create!(insurer_params)
    render :show
  end

  def update
    @insurer.update!(insurer_params)
    render :show
  end

  private

  def fetch_insurer
    @insurer = @unit.insurers.find(params[:id])
  end

  def insurer_params
    permitted = params.permit(:name, :ans_code, :integration_code, :notes, :plans_scope, :active, :card_min_digits, :card_max_digits,
                              :card_validity_required, :payment_term_days,
                              plans: %i[id name code kind integration_code notes excluded exclusion_reason active])
    permitted[:plans_attributes] = permitted.delete(:plans) if permitted.key?(:plans)
    permitted
  end
end
