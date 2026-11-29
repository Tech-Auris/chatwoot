# "Parar fluxo" on a conversation: ends the execution and leaves the AI off,
# because whoever stopped it is taking over (also on the Secretária block).
class Api::V1::Accounts::FlowExecutionsController < Api::V1::Accounts::BaseController
  def stop
    execution = FlowExecution.where(account_id: Current.account.id).find(params[:id])
    authorize execution.conversation, :show?
    Flows::FinishService.new(execution, :stopped_manually).perform
    render json: execution.reload.as_json_payload
  end
end
