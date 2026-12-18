# The items of the clinic's ERP, by category, for linking the clinic records to them
# (ErpCatalog::Source). Searching is for who edits the clinic records (administrators and
# managers); `resolve` (code => name, nil when the ERP doesn't have it) for every member.
# A category the account's ERP can't list answers 404; the ERP failing answers 502.
class Api::V1::Accounts::ErpCatalogController < Api::V1::Accounts::BaseController
  before_action -> { authorize(ClinicUnit, action_name == 'index' ? :update? : :show?) }
  before_action :fetch_source

  def index
    items = @source.search(params[:category], params[:q], scope: params[:insurer_code].presence,
                                                          refresh: ActiveModel::Type::Boolean.new.cast(params[:refresh]))
    render json: { payload: items }
  end

  def resolve
    names = Array(params[:codes]).map(&:to_s).uniq.index_with do |code|
      @source.find(params[:category], code, scope: params[:insurer_code].presence)&.dig(:name)
    end
    render json: { payload: names }
  end

  private

  def fetch_source
    @source = ErpCatalog::Source.for(Current.account)
    head :not_found unless @source&.categories&.include?(params[:category])
  end

  rescue_from ErpCatalog::Source::Error do |error|
    render json: { message: error.message }, status: :bad_gateway
  end
end
