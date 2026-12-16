# The clinic's AI assistant and the tools it has, read-only (edited in Super Admin).
class Api::V1::Accounts::ClinicAiProfilesController < Api::V1::Accounts::BaseController
  def show
    authorize(AccountAiProfile)
    @profile = Current.account.account_ai_profile
    @tools = Current.account.account_ai_tools.includes(:ai_tool).order('ai_tools.name')
  end
end
