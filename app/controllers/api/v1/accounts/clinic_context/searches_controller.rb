# Hybrid search over the clinic's base layer for the secretary AI (the n8n "1.4 Hybrid Search Engine"),
# with the account's API access token. Only for accounts migrated off the Dashboard.
#   POST /api/v1/accounts/:account_id/clinic_context/search
#   { query, entity_types[], unidade?, match_count } → [{ entity_type, titulo, texto, refs, score }]
class Api::V1::Accounts::ClinicContext::SearchesController < Api::V1::Accounts::BaseController
  def create
    authorize(ClinicUnit, :index?)
    render json: Clinic::HybridSearch.new(account: Current.account, query: params[:query], entity_types: params[:entity_types],
                                          unit: params[:unidade], match_count: params[:match_count]).perform
  end
end
