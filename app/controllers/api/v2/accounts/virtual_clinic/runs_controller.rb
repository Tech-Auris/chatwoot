# What the AI team did on its own for this person: routine runs (the
# silent ones too), background tasks and hand-offs, newest first.
class Api::V2::Accounts::VirtualClinic::RunsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  SHOWN = 50

  before_action { authorize :virtual_clinic, :show? }

  def index
    runs = Current.account.virtual_clinic_routine_runs.where(user: Current.user)
    runs = runs.where(kind: params[:kind]) if params[:kind].present?
    runs = runs.where(routine_id: params[:routine_id]) if params[:routine_id].present?
    render json: { runs: runs.order(created_at: :desc).limit(SHOWN).map(&:push_event_data) }
  end
end
