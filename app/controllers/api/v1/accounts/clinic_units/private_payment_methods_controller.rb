class Api::V1::Accounts::ClinicUnits::PrivatePaymentMethodsController < Api::V1::Accounts::ClinicUnits::BaseController
  def index
    render json: { payload: filter_active(@unit.private_payment_methods).order(:id).map { |method| payload(method) } }
  end

  def create
    render json: { payload: payload(@unit.private_payment_methods.create!(method_params)) }
  end

  def update
    method = @unit.private_payment_methods.find(params[:id])
    method.update!(method_params)
    render json: { payload: payload(method) }
  end

  private

  def method_params
    params.permit(:payment_method, :notes, :integration_code, :active)
  end

  def payload(method)
    method.slice(:id, :payment_method, :notes, :integration_code, :active)
  end
end
