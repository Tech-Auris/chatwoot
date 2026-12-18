# The Stop button (T06): a flag in Redis per answer being written, read by
# VirtualClinic::AnswerService before each tool call (and by the teammate it
# asked, through the parent answer). An answer stopped ends as `cancelled`.
module VirtualClinic::Stop
  TTL = 15.minutes

  class Stopped < StandardError; end

  module_function

  def request!(message_id)
    Redis::Alfred.setex(key(message_id), 1, TTL)
  end

  def requested?(*message_ids)
    message_ids.compact.any? { |id| Redis::Alfred.exists?(key(id)) }
  end

  def key(message_id)
    "virtual_clinic:stop:#{message_id}"
  end
end
