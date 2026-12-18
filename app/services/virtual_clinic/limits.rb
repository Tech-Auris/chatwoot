# The limits of Auris Agents not yet decided by the team, each one changeable
# by ENV (documented in .env.example).
module VirtualClinic::Limits
  def self.routines
    ENV.fetch('AURIS_AGENTS_MAX_ROUTINES', 20).to_i
  end

  def self.memories
    ENV.fetch('AURIS_AGENTS_MAX_MEMORIES', 200).to_i
  end

  def self.tool_calls_per_minute
    ENV.fetch('AURIS_AGENTS_TOOL_CALLS_PER_MINUTE', 60).to_i
  end

  def self.tasks_per_day
    ENV.fetch('AURIS_AGENTS_MAX_TASKS_PER_DAY', 20).to_i
  end

  # Tool calls of a background task (a conversation has AnswerService::MAX_TOOL_CALLS).
  def self.task_tool_calls
    ENV.fetch('AURIS_AGENTS_TASK_TOOL_CALLS', 25).to_i
  end

  # How deep one AI teammate may hand a task to another (AskTeammateTool).
  HANDOFF_DEPTH = 2
end
