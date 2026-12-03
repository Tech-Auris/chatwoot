# The flow builder was turned off for the account: every conversation still in a flow ends
# (on the Secretária untouched, elsewhere with the AI back to what it was).
class Flows::DisableAccountJob < ApplicationJob
  queue_as :default

  def perform(account)
    return if account.feature_flow_builder?

    FlowExecution.unfinished.where(account_id: account.id).find_each do |execution|
      Flows::FinishService.new(execution, :flag_disabled).perform
    end
  end
end
