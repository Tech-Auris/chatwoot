# Runs one due routine (VirtualClinic::RoutineRunJob): turned off when the
# owner left the account, skipped on the Free plan, paused after 3 failures
# in a row.
class VirtualClinic::RoutineRunner
  def initialize(routine, context: nil)
    @routine = routine
    @context = context
  end

  def perform
    return disable! unless @routine.account.account_users.exists?(user: @routine.owner)
    return unless VirtualClinic::Plan.allows?(@routine.account, 'routines')

    run = VirtualClinic::RunExecutor.new(create_run, silent: @routine.silent).perform
    @routine.reload
    run.failed? ? @routine.failed! : @routine.update!(consecutive_failures: 0)
    run
  end

  private

  def create_run
    @routine.account.virtual_clinic_routine_runs.create!(
      routine: @routine, agent_key: @routine.agent_key, user: @routine.owner, kind: :routine, status: :running,
      prompt: [@routine.prompt, @context].compact.join("\n\n"), started_at: Time.current
    )
  end

  def disable!
    @routine.update!(status: :disabled)
    VirtualClinic::Audit.log(account: @routine.account, action: 'routine_disabled', subject: @routine, details: { reason: 'owner_left' })
    nil
  end
end
