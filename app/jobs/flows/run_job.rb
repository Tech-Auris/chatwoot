class Flows::RunJob < ApplicationJob
  queue_as :high

  def perform(execution_id, input = {})
    execution = FlowExecution.find_by(id: execution_id)
    return if execution.nil? || !execution.unfinished?

    Flows::Runner.new(execution, input).perform
  end
end
