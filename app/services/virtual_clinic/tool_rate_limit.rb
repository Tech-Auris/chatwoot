# Caps the MCP calls of the whole account per minute
# (AURIS_AGENTS_TOOL_CALLS_PER_MINUTE), so a routine in a loop stops there.
class VirtualClinic::ToolRateLimit
  def self.take(account)
    key = "auris_agents:tool_calls:#{account.id}:#{Time.current.to_i / 60}"
    count = Redis::Alfred.incr(key)
    Redis::Alfred.expire(key, 120) if count == 1
    count <= VirtualClinic::Limits.tool_calls_per_minute
  end
end
