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
  # Someone took the conversation (or it closed): a flow that called this one ("Executar fluxo")
  # ends with it. Any other ending gives the conversation back to that flow, which goes on.
  CASCADE = %w[human_replied handed_to_team stopped_manually ai_enabled_elsewhere resolved flag_disabled].freeze

  def initialize(execution, reason)
    @execution = execution
    @reason = reason.to_s
  end

  def perform
    resolve = @reason == 'closed_resolved'
    reason = resolve ? 'closed' : @reason
    held = FlowExecution.where(id: @execution.id).pick(:takeover)
    return false unless close(reason)

    parent = waiting_parent
    hand_back = hand_back?(parent, held, reason)
    settle(reason, held: held && !hand_back, resolve: resolve)
    @execution.log!('finished', reason: reason)
    finish_called_flow(reason)
    return_to(parent, reason, hand_back) if parent
    Flows::Broadcast.perform(@execution.conversation) if @execution.conversation
    true
  end

  private

  def hand_back?(parent, held, reason)
    parent.present? && held && CASCADE.exclude?(reason)
  end

  # A conversation handed back to the flow that called this one keeps its AI as it is.
  def settle(reason, held:, resolve:)
    conversation = @execution.conversation
    return if conversation.nil?

    Flows::Actor.as(@execution.flow, depth: @execution.chain_depth) do
      apply_ai(conversation, reason, held)
      conversation.reload.resolved! if resolve && !conversation.resolved?
    end
  end

  def close(reason)
    unfinished = FlowExecution::UNFINISHED_STATUSES.map { |status| FlowExecution.statuses[status] }
    updated = FlowExecution.where(id: @execution.id, status: unfinished)
                           .update_all(status: FlowExecution.statuses[FlowExecution.end_status_for(reason)], ended_reason: reason, # rubocop:disable Rails/SkipsModelValidations
                                       ended_at: Time.current, updated_at: Time.current)
    @execution.reload if updated.positive?
    updated.positive?
  end

  def waiting_parent
    id = @execution.context['parent_execution_id']
    return if id.blank?

    parent = FlowExecution.waiting.find_by(id: id, waiting_for: 'subflow')
    parent if parent && parent.context['subflow_execution_id'].to_i == @execution.id
  end

  def return_to(parent, reason, hand_back)
    return self.class.new(parent, reason).perform if CASCADE.include?(reason)

    parent.update_columns(takeover: true, ai_enabled_before: @execution.ai_enabled_before) if hand_back # rubocop:disable Rails/SkipsModelValidations
    Flows::RunJob.perform_later(parent.id, 'kind' => 'subflow_done', 'child_id' => @execution.id,
                                           'status' => @execution.status, 'flow_name' => @execution.flow.name)
  end

  # A run that ends while waiting for the flow it called ends that flow too.
  def finish_called_flow(reason)
    return unless @execution.waiting_for == 'subflow'

    called = FlowExecution.find_by(id: @execution.context['subflow_execution_id'])
    self.class.new(called, reason).perform if called&.unfinished?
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
