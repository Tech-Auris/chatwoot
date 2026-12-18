# Every minute: claims the routines due now (one at a time, so two workers
# never run the same one) and queues each run. The claim moves `next_run_at`
# to the following time, or finishes a routine that runs only once.
class VirtualClinic::RoutineSchedulerJob < ApplicationJob
  queue_as :auris_agents
  BATCH = 50

  def perform
    now = Time.current
    VirtualClinicRoutine.due(now).order(:next_run_at).limit(BATCH).each do |routine|
      VirtualClinic::RoutineRunJob.perform_later(routine.id) if claim(routine, now)
    end
  end

  private

  def claim(routine, now)
    following = routine.following_run(now)
    changes = { next_run_at: following, last_run_at: now, updated_at: now }
    changes[:status] = VirtualClinicRoutine.statuses[:finished] if following.nil?
    VirtualClinicRoutine.where(id: routine.id, next_run_at: routine.next_run_at, status: :active).update_all(changes) == 1 # rubocop:disable Rails/SkipsModelValidations
  end
end
