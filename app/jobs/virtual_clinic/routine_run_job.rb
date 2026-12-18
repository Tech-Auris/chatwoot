class VirtualClinic::RoutineRunJob < ApplicationJob
  queue_as :auris_agents

  def perform(routine_id, context = nil)
    routine = VirtualClinicRoutine.find_by(id: routine_id)
    VirtualClinic::RoutineRunner.new(routine, context: context).perform if routine
  end
end
