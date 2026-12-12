# Live status of the AI team, polled by the Clínica virtual every 30 s.
# Only the teammates this member sees (VirtualClinicPolicy#sees?).
class Api::V2::Accounts::VirtualClinic::StatusesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  def show
    authorize :virtual_clinic, :ai_team_visible?
    status = ::VirtualClinic::StatusBuilder.new(account: Current.account, account_user: Current.account_user).build
    policy = VirtualClinicPolicy.new(pundit_user, :virtual_clinic)
    render json: status.select { |persona, _| policy.sees?(persona) }
  end
end
