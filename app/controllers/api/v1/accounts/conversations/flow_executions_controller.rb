# The "Fluxo" section of a conversation: current and last executions with the
# timeline, and "Iniciar fluxo" (any agent who can see the conversation).
class Api::V1::Accounts::Conversations::FlowExecutionsController < Api::V1::Accounts::Conversations::BaseController
  EVENTS_LIMIT = 50
  PREVIOUS_LIMIT = 5

  before_action :ensure_flow_builder

  def index # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity
    executions = @conversation.flow_executions.includes(:flow, :flow_version).order(started_at: :desc, id: :desc).limit(PREVIOUS_LIMIT + 1).to_a
    current = executions.find(&:unfinished?)
    shown = current || executions.first
    previous = (executions - [current]).first(PREVIOUS_LIMIT)
    events = shown ? shown.events.order(:created_at, :id).last(EVENTS_LIMIT) : []
    render json: {
      current: current&.as_json_payload, previous: previous.map(&:as_json_payload),
      events: events.map(&:as_json_payload),
      available_flows: Current.account.flows.live.where.not(published_version_id: nil).order(:name).map do |flow|
        { id: flow.id, name: flow.name, status: flow.status }
      end
    }
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity

  def create
    flow = Current.account.flows.live.find(params[:flow_id])
    outcome = Flows::StartService.new(flow: flow, conversation: @conversation, started_by: :manual).perform
    unless outcome.started?
      return render json: { error: I18n.t("flows.start_errors.#{outcome.reason}"), reason: outcome.reason },
                    status: :unprocessable_entity
    end

    render json: outcome.execution.as_json_payload
  end

  private

  def render_start_error(reason)
    render json: { error: I18n.t("flows.start_errors.#{reason}"), reason: reason }, status: :unprocessable_entity
  end

  def ensure_flow_builder
    render json: { error: 'Flow builder is not enabled for this account.' }, status: :forbidden unless Current.account.feature_flow_builder?
  end
end
