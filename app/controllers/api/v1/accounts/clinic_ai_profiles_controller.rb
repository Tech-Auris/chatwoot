# The clinic's AI assistant and the tools it has, read-only (edited in Super Admin) but for the
# secretary's name, shared with the Clínica virtual (Clinic::SecretaryName).
class Api::V1::Accounts::ClinicAiProfilesController < Api::V1::Accounts::BaseController
  before_action :fetch_tools

  def show
    authorize(AccountAiProfile)
    @profile = Current.account.account_ai_profile
  end

  def update
    authorize(AccountAiProfile)
    Clinic::SecretaryName.new(Current.account).update!(params.require(:assistant_name))
    @profile = Current.account.reload.account_ai_profile
    render :show
  end

  private

  def fetch_tools
    @tools = Current.account.account_ai_tools.includes(:ai_tool).order('ai_tools.name')
  end
end
