# Ends an execution once (the first caller wins) and leaves the AI where the
# end reason says (see the "Como o fluxo termina" table of the epic):
#   restore  — back to what it was when the flow took over;
#   off      — stays off (a human or a team takes over);
#   untouched — whoever ended it already set it (AI turned on elsewhere,
#               Secretária transferred, replaced by another flow).
# An execution parked on the Secretária never touches the AI when it ends,
# except "Parar fluxo" by an agent, which turns it off.
class Flows::FinishService
  RESTORE = %w[closed resolved secretary_unavailable error loop_limit no_reply expired flow_stopped flag_disabled].freeze
  OFF = %w[handed_to_team human_replied stopped_manually].freeze

  def initialize(execution, reason, replaced_by: nil)
    @execution = execution
    @reason = reason.to_s
    @replaced_by = replaced_by
  end

  def perform
    resolve = @reason == 'closed_resolved'
    reason = resolve ? 'closed' : @reason
    in_secretary = FlowExecution.where(id: @execution.id).pick(:waiting_for) == 'secretary'
    return false unless close(reason)

    Flows::Actor.as(@execution.flow) do
      apply_ai(reason, in_secretary)
      conversation.reload.resolved! if resolve && !conversation.resolved?
    end
    @execution.log!('finished', reason: reason)
    Flows::Broadcast.perform(conversation)
    true
  end

  private

  def conversation
    @execution.conversation
  end

  def close(reason)
    updated = FlowExecution.where(id: @execution.id, status: FlowExecution::UNFINISHED_STATUSES.map { |s| FlowExecution.statuses[s] })
                           .update_all( # rubocop:disable Rails/SkipsModelValidations
                             status: FlowExecution.statuses[FlowExecution.end_status_for(reason)], ended_reason: reason,
                             ended_at: Time.current, replaced_by_id: @replaced_by&.id, updated_at: Time.current
                           )
    @execution.reload if updated.positive?
    updated.positive?
  end

  def apply_ai(reason, in_secretary)
    return apply_ai_status(false) if reason == 'stopped_manually'
    return if in_secretary

    if RESTORE.include?(reason)
      apply_ai_status(@execution.ai_enabled_before)
    elsif OFF.include?(reason)
      apply_ai_status(false)
    end
  end

  def apply_ai_status(enabled)
    conversation.reload.set_ai_status!(enabled)
  end
end
