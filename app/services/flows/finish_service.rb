# Ends a run once (the first caller wins). Only a run that took over the
# conversation touches the AI when it ends, as the epic's table says:
#   restore — back to what it was when the run took over;
#   off     — stays off (a human or a team takes over).
# Two endings turn the AI off whatever the run was doing: "Transferir para a
# equipe" and "Parar fluxo" by an agent (whoever stopped it is taking over).
class Flows::FinishService
  RESTORE = %w[closed resolved secretary_unavailable error loop_limit ended_with_error no_reply expired flow_stopped
               flag_disabled].freeze
  OFF = %w[human_replied].freeze
  ALWAYS_OFF = %w[handed_to_team stopped_manually].freeze

  def initialize(execution, reason)
    @execution = execution
    @reason = reason.to_s
  end

  def perform
    resolve = @reason == 'closed_resolved'
    reason = resolve ? 'closed' : @reason
    held = FlowExecution.where(id: @execution.id).pick(:takeover)
    return false unless close(reason)

    conversation = @execution.conversation
    if conversation
      Flows::Actor.as(@execution.flow) do
        apply_ai(conversation, reason, held)
        conversation.reload.resolved! if resolve && !conversation.resolved?
      end
    end
    @execution.log!('finished', reason: reason)
    Flows::Broadcast.perform(conversation) if conversation
    true
  end

  private

  def close(reason)
    unfinished = FlowExecution::UNFINISHED_STATUSES.map { |status| FlowExecution.statuses[status] }
    updated = FlowExecution.where(id: @execution.id, status: unfinished)
                           .update_all(status: FlowExecution.statuses[FlowExecution.end_status_for(reason)], ended_reason: reason, # rubocop:disable Rails/SkipsModelValidations
                                       ended_at: Time.current, updated_at: Time.current)
    @execution.reload if updated.positive?
    updated.positive?
  end

  def apply_ai(conversation, reason, held)
    return conversation.reload.set_ai_status!(false) if ALWAYS_OFF.include?(reason)
    return unless held

    if RESTORE.include?(reason)
      conversation.reload.set_ai_status!(@execution.ai_enabled_before)
    elsif OFF.include?(reason)
      conversation.reload.set_ai_status!(false)
    end
  end
end
