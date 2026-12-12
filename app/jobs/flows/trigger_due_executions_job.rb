# Every minute: hands due waits ("sem resposta", Espera, reminders) to
# Flows::RunJob, and ends executions whose worker died. A run that died while
# `executing` is never replayed (its block may already have messaged the
# patient); it ends with an error so the conversation is not left with the AI
# off and nobody answering. The same goes for a start/resume job that was lost.
class Flows::TriggerDueExecutionsJob < ApplicationJob
  queue_as :scheduled_jobs

  SWEEP_LIMIT = 1000

  def perform
    FlowExecution.due.order(:due_at).limit(SWEEP_LIMIT).pluck(:id).each do |id|
      Flows::RunJob.perform_later(id, 'kind' => 'timeout')
    end

    stale = FlowExecution.stale_executing.or(FlowExecution.running.where(updated_at: ...FlowExecution::STALE_EXECUTING_TIMEOUT.ago))
    stale.limit(SWEEP_LIMIT).each { |execution| Flows::FinishService.new(execution, :error).perform }
  end
end
