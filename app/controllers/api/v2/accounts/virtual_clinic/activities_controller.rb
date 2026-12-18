# What the agents are doing right now in one of the user's conversations
# (T01c), for whoever opens or reloads the page in the middle of the work.
class Api::V2::Accounts::VirtualClinic::ActivitiesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'

  def show
    authorize :virtual_clinic, :show?
    thread = VirtualClinicThread.where(account: Current.account, user: Current.user).find(params.require(:conversation_id))
    render json: { runs: ::VirtualClinic::Activity.running(user: Current.user, thread: thread) }
  end
end
