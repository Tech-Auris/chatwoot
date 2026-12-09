# Only reads the stored Retrospectiva numbers (worked out by
# Retrospective::ComputeAllJob or the preview rake task); 204 when the account
# has nothing to show right now.
class Api::V1::Accounts::RetrospectivesController < Api::V1::Accounts::BaseController
  def show
    authorize :retrospective, :show?
    campaign = Retrospective::Campaign.new(Current.account)
    return head :no_content unless params[:year].to_i == Retrospective::Campaign::YEAR && campaign.visible?

    render json: campaign
  end
end
