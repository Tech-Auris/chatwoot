class Api::V1::Accounts::AccessProfilesController < Api::V1::Accounts::BaseController
  before_action :fetch_access_profile, only: [:show, :update, :destroy]
  before_action :check_authorization

  def index
    @access_profiles = Current.account.access_profiles.order(default: :desc, base_role: :desc, name: :asc)
    @member_counts = Current.account.account_users.where.not(access_profile_id: nil).group(:access_profile_id).count
                            .merge(Current.account.access_profiles.defaults.to_h { |profile| [profile.id, profile.members.count] })
  end

  def show; end

  def create
    @access_profile = Current.account.access_profiles.create!(permitted_params)
  end

  def update
    @access_profile.update!(permitted_params)
  end

  def destroy
    @access_profile.destroy!
    head :ok
  end

  # What the editor draws: groups, capabilities, the default and ceiling of each base role and the
  # dependencies, so the dashboard never duplicates the rules.
  def catalog
    render json: { groups: FeatureAccess::GROUPS, payload: FeatureAccess.new(Current.account).catalog }
  end

  private

  def fetch_access_profile
    @access_profile = Current.account.access_profiles.find(params[:id])
  end

  def check_authorization
    authorize(@access_profile || AccessProfile)
  end

  def permitted_params
    params.require(:access_profile).permit(:name, :description, :base_role, permissions: {})
  end
end
