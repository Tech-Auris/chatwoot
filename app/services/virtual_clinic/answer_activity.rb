# "What the agents are doing" (T01c) for VirtualClinic::AnswerService: the
# live steps of the question the person is waiting for (a teammate asked along
# the way adds its steps to the same run), and the label and duration of each
# tool call, kept on the answer for "ver passos".
module VirtualClinic::AnswerActivity
  # How an answer ends, as a state of the activity bar.
  ACTIVITY_STATES = { done: 'done', cancelled: 'stopped', failed: 'failed' }.freeze

  private

  def activity
    @activity ||= VirtualClinic::Activity.new(chain.last || @answer)
  end

  def track_tool_call(call)
    close_tool_call
    label = VirtualClinic::ActivityLabels.for_tool(call.name)
    @tool_calls << { name: call.name, arguments: call.arguments.except('account_id'), label_key: label }
    @tool_started = clock
    return if call.name.start_with?('perguntar_') # AskTeammateTool says who it asks

    state = label == VirtualClinic::ActivityLabels::WAITING_APPROVAL ? :waiting_approval : :tool
    activity.step!(state, label, agent_key: @persona.key)
  end

  def close_tool_call
    return unless @tool_started && @tool_calls&.last

    @tool_calls.last[:duration_ms] = ((clock - @tool_started) * 1000).round
    @tool_started = nil
  end

  def finish_activity(status)
    close_tool_call
    activity.finish!(ACTIVITY_STATES.fetch(status), agent_key: @persona.key) unless @delegated
  end

  def clock
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
