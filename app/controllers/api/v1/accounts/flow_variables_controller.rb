# "Variáveis" tab of the Fluxos screen: the account's {{vars.*}} values.
class Api::V1::Accounts::FlowVariablesController < Api::V1::Accounts::BaseController
  before_action :ensure_flow_builder
  before_action :fetch_variable, only: %i[update destroy]
  before_action -> { authorize(@variable || FlowVariable) }

  def index
    render json: { payload: Current.account.flow_variables.order(:key).map(&:as_json_payload) }
  end

  def create
    variable = Current.account.flow_variables.create!(variable_params)
    render json: variable.as_json_payload
  end

  def update
    @variable.update!(variable_params)
    render json: @variable.as_json_payload
  end

  def destroy
    @variable.destroy!
    head :ok
  end

  private

  def variable_params
    params.permit(:key, :value)
  end

  def ensure_flow_builder
    render json: { error: 'Flow builder is not enabled for this account.' }, status: :forbidden unless Current.account.feature_flow_builder?
  end

  def fetch_variable
    @variable = Current.account.flow_variables.find(params[:id])
  end
end
