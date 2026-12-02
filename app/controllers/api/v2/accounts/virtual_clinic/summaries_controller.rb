# Which summaries the person wants from Helena or Luciano (`persona`, Helena
# by default): daily, weekly, monthly, and at what hour. Only administrators
# and managers whose access profile lets them talk to that teammate.
class Api::V2::Accounts::VirtualClinic::SummariesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  before_action { authorize :virtual_clinic, :ai_team_manager? }

  def show
    render json: payload(summary)
  end

  def update
    record = summary
    record.update!(summary_params)
    render json: payload(record)
  end

  private

  def summary
    persona = params[:persona].presence || 'manager'
    raise ActiveRecord::RecordNotFound unless VirtualClinicSummary.personas.key?(persona)
    raise Pundit::NotAuthorizedError unless VirtualClinicPolicy.new(pundit_user, :virtual_clinic).access?(persona)

    Current.account.virtual_clinic_summaries.find_or_initialize_by(user: Current.user, persona: persona)
  end

  def summary_params
    params.permit(:daily, :weekly, :monthly, :hour)
  end

  def payload(record)
    record.slice(:daily, :weekly, :monthly, :hour)
  end
end
