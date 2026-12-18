# "Aguardando aprovação" (T10, Padrão): the writes the AI team asked for this
# person, from the chat, routines and tasks. Each one is approved (maybe
# edited) or refused here; the token in the list is good for one decision.
class Api::V2::Accounts::VirtualClinic::PendingActionsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'
  SHOWN = 50

  before_action { authorize :virtual_clinic, :show? }
  before_action { require_plan!('write_actions') }
  before_action :set_pending, only: %i[approve refuse]

  def index
    scope = Current.account.virtual_clinic_pending_actions.where(user: Current.user)
    scope = params[:ids].present? ? scope.where(id: Array(params[:ids])) : scope.pending
    render json: { pending_actions: scope.order(created_at: :desc).limit(SHOWN).map { |pending| with_token(pending) } }
  end

  def approve
    approval.approve!(params[:params]&.to_unsafe_h || {})
    render json: with_token(@pending.reload)
  rescue ::VirtualClinic::PendingActionApproval::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def refuse
    approval.refuse!
    render json: with_token(@pending.reload)
  rescue ::VirtualClinic::PendingActionApproval::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def set_pending
    @pending = Current.account.virtual_clinic_pending_actions.find_by!(id: params[:id], user: Current.user)
  end

  def approval
    ::VirtualClinic::PendingActionApproval.new(@pending, account_user: Current.account_user, token: params[:token])
  end

  def with_token(pending)
    pending.pending? ? pending.as_json.merge(token: pending.reissue_token!) : pending.as_json
  end
end
