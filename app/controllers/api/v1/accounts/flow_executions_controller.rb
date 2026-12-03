# The "Execuções" tabs: the flow editor's (one flow) and the Fluxos screen's
# (every flow of the account, optionally filtered by `flow_id`), with status
# and date filters, one run's detail with the graph it used, and "Parar fluxo"
# (from a conversation or from those tabs: the AI stays off, because whoever
# stopped it is taking over).
class Api::V1::Accounts::FlowExecutionsController < Api::V1::Accounts::BaseController
  PER_PAGE = 50

  before_action :fetch_flow, only: :show
  before_action :fetch_listed_flow, only: :index

  def index
    page = [params[:page].to_i, 1].max
    executions = filtered.order(started_at: :desc, id: :desc).offset((page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    render json: { payload: executions.first(PER_PAGE).map { |execution| row(execution) },
                   meta: { page: page, has_more: executions.size > PER_PAGE } }
  end

  def show
    execution = @flow.executions.includes(:flow, :flow_version, :contact, :conversation).find(params[:id])
    render json: row(execution).merge(events: execution.events.order(:created_at, :id).map(&:as_json_payload),
                                      graph: execution.flow_version.graph)
  end

  def stop
    execution = FlowExecution.where(account_id: Current.account.id).find(params[:id])
    authorize(execution.conversation || execution.flow, :show?)
    Flows::FinishService.new(execution, :stopped_manually).perform
    render json: row(execution.reload)
  end

  private

  def fetch_flow
    @flow = Current.account.flows.find(params[:flow_id])
    authorize @flow, :show?
  end

  def fetch_listed_flow
    return fetch_flow if params[:flow_id].present?

    authorize Flow, :index?
  end

  def filtered
    scope = (@flow&.executions || FlowExecution.where(account_id: Current.account.id))
            .includes(:flow, :flow_version, :contact, :conversation)
    scope = scope.where(status: params[:status]) if FlowExecution.statuses.key?(params[:status])
    scope.where(started_at: time_param(:started_from)..time_param(:started_to))
  end

  def time_param(key)
    Time.zone.at(params[key].to_i) if params[key].present?
  end

  def row(execution)
    execution.as_json_payload.merge(contact: execution.contact&.slice(:id, :name),
                                    conversation_display_id: execution.conversation&.display_id)
  end
end
