# One run of an AI teammate on its own: a routine (`routine`), a background
# task (`task`, T09) or a hand-off from another teammate (`handoff`, T15).
# Keeps what it cost and what came out, and can be stopped (T06).
class VirtualClinicRoutineRun < ApplicationRecord
  belongs_to :routine, class_name: 'VirtualClinicRoutine', optional: true
  belongs_to :account
  belongs_to :user, optional: true

  enum :kind, { routine: 0, task: 1, handoff: 2 }
  enum :status, { running: 0, done: 1, no_update: 2, cancelled: 3, failed: 4 }

  validates :agent_key, presence: true

  def finished?
    !running?
  end

  # Stop (T06): the answer being written ends at its next tool call; a run
  # that didn't start writing ends now.
  def stop!
    return unless running?

    VirtualClinicPendingAction.discard_for(message_id: message_id, run_id: id)
    return VirtualClinic::Stop.request!(message_id) if message_id

    update!(status: :cancelled, finished_at: Time.current)
  end

  # For the notifications: who did it and what came out.
  def persona
    agent_key
  end

  def message
    result.to_s.truncate(200)
  end

  # `account_id` is required: the dashboard drops cable events of other accounts.
  def push_event_data
    { id: id, kind: kind, status: status, persona: agent_key, agent_key: agent_key, routine_id: routine_id,
      prompt: prompt, result: result, cost_usd: cost_usd&.to_f, requested_by_agent: requested_by_agent,
      thread_id: thread_id, message_id: message_id, started_at: started_at&.to_i, finished_at: finished_at&.to_i,
      account_id: account_id }
  end
end
