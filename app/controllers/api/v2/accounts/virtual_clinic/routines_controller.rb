# The routines of Auris Agents (Padrão plan). A routine is created when the
# person confirms the card the AI proposed (`criar_rotina`), runs as its
# owner and can be paused, resumed and deleted by them (administrators see
# and change every routine of the clinic). Every change is audited.
class Api::V2::Accounts::VirtualClinic::RoutinesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'

  before_action { authorize :virtual_clinic, :show? }
  before_action(except: :index) { require_plan!('routines') }
  before_action :set_routine, only: %i[update destroy]

  def index
    render json: { routines: visible.order(:created_at).map(&:as_json), limit: ::VirtualClinic::Limits.routines }
  end

  def create
    raise Pundit::NotAuthorizedError unless ::VirtualClinic::AgentAccess.allows?(Current.account, Current.account_user, params[:agent_key])

    routine = Current.account.virtual_clinic_routines.new(routine_params.merge(owner: Current.user))
    if routine.save
      audit(routine, 'routine_created')
      render json: routine.as_json
    else
      render json: { message: routine.errors.full_messages.join(' ') }, status: :unprocessable_entity
    end
  end

  # Pausing and resuming (`status`); resuming starts the failure count over.
  def update
    status = params.require(:status)
    raise ActionController::BadRequest, 'Invalid status' unless %w[active paused].include?(status)

    @routine.status = status
    if status == 'active'
      @routine.consecutive_failures = 0
      @routine.next_run_at = @routine.following_run if @routine.on_schedule?
    end
    @routine.save!
    audit(@routine, status == 'active' ? 'routine_resumed' : 'routine_paused')
    render json: @routine.as_json
  end

  def destroy
    @routine.destroy!
    audit(@routine, 'routine_deleted')
    head :ok
  end

  private

  def visible
    routines = Current.account.virtual_clinic_routines.includes(:owner)
    Current.account_user.administrator? ? routines : routines.where(owner: Current.user)
  end

  def set_routine
    @routine = visible.find(params[:id])
  end

  def routine_params
    params.permit(:agent_key, :prompt, :trigger_type, :event_key, :silent, schedule: [:kind, :time, :day, :date, { weekdays: [] }])
  end

  def audit(routine, action)
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, agent_key: routine.agent_key, action: action,
                               subject: routine, details: { prompt: routine.prompt, schedule: routine.schedule, event_key: routine.event_key })
  end
end
