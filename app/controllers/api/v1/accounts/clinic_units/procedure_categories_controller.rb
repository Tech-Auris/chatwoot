# The unit's procedure categories, plus the global types to pick from.
class Api::V1::Accounts::ClinicUnits::ProcedureCategoriesController < Api::V1::Accounts::ClinicUnits::BaseController
  def index
    categories = filter_active(@unit.procedure_categories).includes(:kind)
    render json: {
      payload: categories.sort_by(&:display_name).map { |category| payload(category) },
      kinds: ProcedureCategoryKind.active.order(:id).map { |kind| kind.slice(:id, :key, :name) }
    }
  end

  def create
    render json: { payload: payload(@unit.procedure_categories.create!(category_params)) }
  end

  def update
    category = @unit.procedure_categories.find(params[:id])
    category.update!(category_params)
    render json: { payload: payload(category) }
  end

  private

  def category_params
    params.permit(:procedure_category_kind_id, :name, :description, :requires_specific_professional, :active)
  end

  def payload(category)
    category.slice(:id, :procedure_category_kind_id, :name, :description, :requires_specific_professional, :active)
            .merge(display_name: category.display_name)
  end
end
