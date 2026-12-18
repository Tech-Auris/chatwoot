# Runs one background task (VirtualClinic::StartTaskTool).
class VirtualClinic::TaskRunJob < ApplicationJob
  queue_as :auris_agents

  def perform(run_id)
    run = VirtualClinicRoutineRun.find_by(id: run_id)
    VirtualClinic::RunExecutor.new(run, budget: VirtualClinic::Limits.task_tool_calls).perform if run&.running?
  end
end
