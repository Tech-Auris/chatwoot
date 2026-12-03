# What a block handler tells the runner to do next.
#   continue(handle) — follow the block's output `handle`;
#   wait(kind)       — park the execution (reply, time or secretary);
#   delay(seconds)   — come back to the same block later (pauses between balloons);
#   finish(reason)   — end the execution (Flows::FinishService).
Flows::Result = Struct.new(:type, :handle, :wait_for, :due_at, :seconds, :reason, keyword_init: true) do
  def self.continue(handle) = new(type: :continue, handle: handle.to_s)
  def self.wait(kind, due_at: nil) = new(type: :wait, wait_for: kind.to_s, due_at: due_at)
  def self.delay(seconds) = new(type: :delay, seconds: seconds)
  def self.finish(reason) = new(type: :finish, reason: reason.to_s)

  def continue? = type == :continue
  def wait? = type == :wait
  def delay? = type == :delay
  def finish? = type == :finish
end
