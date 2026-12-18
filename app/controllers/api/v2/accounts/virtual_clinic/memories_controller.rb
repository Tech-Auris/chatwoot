# "O que a IA lembra": every member sees the clinic's memories and their own.
# Writing, editing and deleting are Padrão features (on Free an LGPD request
# goes to Auris support); a clinic memory is changed by administrators and
# managers, a personal one by its owner. Every change is audited.
class Api::V2::Accounts::VirtualClinic::MemoriesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'

  before_action { authorize :virtual_clinic, :show? }
  before_action(except: :index) { require_plan!('memory_edit') }
  before_action :set_memory, only: %i[update destroy]

  def index
    render json: { memories: visible.order(updated_at: :desc).map(&:as_json),
                   limit: ::VirtualClinic::Limits.memories, count: Current.account.virtual_clinic_memories.active.count }
  end

  def create
    memory = Current.account.virtual_clinic_memories.new(origin: :manual, created_by: Current.user, user: Current.user)
    save(memory, 'memory_saved')
  end

  def update
    save(@memory, 'memory_updated')
  end

  def destroy
    @memory.update!(deleted_at: Time.current)
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'memory_deleted', subject: @memory,
                               details: { text: @memory.text })
    head :ok
  end

  private

  def visible
    memories = Current.account.virtual_clinic_memories.active
    memories.for_clinic.or(memories.for_user.where(user: Current.user))
  end

  def set_memory
    @memory = visible.find(params[:id])
    raise Pundit::NotAuthorizedError if @memory.for_clinic? && !VirtualClinicPolicy.new(pundit_user, :virtual_clinic).ai_team_manager?
  end

  def save(memory, action)
    memory.assign_attributes(params.permit(:text, :scope, :agent_key))
    raise Pundit::NotAuthorizedError if memory.for_clinic? && !VirtualClinicPolicy.new(pundit_user, :virtual_clinic).ai_team_manager?

    if memory.save
      ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: action, subject: memory, details: { text: memory.text })
      render json: memory.as_json
    else
      ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'memory_refused', refused: true,
                                 details: { errors: memory.errors.full_messages })
      render json: { message: memory.errors.full_messages.join(' ') }, status: :unprocessable_entity
    end
  end
end
