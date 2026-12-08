class Api::V1::Accounts::TrackedLinksController < Api::V1::Accounts::BaseController
  before_action :check_authorization
  before_action :fetch_link, only: [:update, :destroy]

  def index
    @links = Current.account.tracked_links.includes(:inbox).order(created_at: :desc)
    @clicks_count = TrackedLinkClick.where(tracked_link_id: @links.map(&:id)).group(:tracked_link_id).count
    @conversations_count = conversations_count_by_source_id
  end

  def create
    @link = Current.account.tracked_links.create!(permitted_params.merge(created_by: Current.user))
    render :show
  end

  def update
    @link.update!(permitted_params)
    render :show
  end

  # Deactivating, not deleting: the short link may already be printed or
  # published, so it keeps redirecting — it only stops attributing origem.
  def destroy
    @link.update!(active: false)
    render :show
  end

  private

  def fetch_link
    @link = Current.account.tracked_links.find(params[:id])
  end

  def conversations_count_by_source_id
    source_id = "conversations.additional_attributes -> 'campaign_referral' ->> 'source_id'"
    Current.account.conversations
           .where("conversations.additional_attributes -> 'campaign_referral' ->> 'source_type' = 'tracked_link'")
           .group(Arel.sql(source_id)).count
  end

  def permitted_params
    params.permit(:name, :inbox_id, :origem, :campaign_name, :message_text, :active)
  end
end
