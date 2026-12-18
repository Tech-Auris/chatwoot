class Api::V1::Accounts::ClinicUnits::PriceTablesController < Api::V1::Accounts::ClinicUnits::BaseController
  def index
    render json: { payload: filter_active(@unit.price_tables).map { |table| payload(table) } }
  end

  def create
    render json: { payload: payload(@unit.price_tables.create!(table_params)) }
  end

  def update
    table = @unit.price_tables.find(params[:id])
    table.update!(table_params)
    render json: { payload: payload(table) }
  end

  private

  def table_params
    params.permit(:name, :notes, :active)
  end

  def payload(table)
    table.slice(:id, :name, :notes, :active)
  end
end
