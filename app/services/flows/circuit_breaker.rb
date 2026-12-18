# Pauses a flow that starts too often: more than FLOW_BREAKER_CONVERSATION_LIMIT runs on one
# conversation, or FLOW_BREAKER_FLOW_LIMIT runs of the flow, in FLOW_BREAKER_WINDOW_MINUTES. That many
# starts means flows are triggering each other (two flows undoing each other's change on 18/12/2026
# flooded the critical queue for every account). The flow shows "pausado automaticamente" on the
# Fluxos screen until someone turns it back on. Only the starts that can loop are counted
# (Flows::StartService#guarded?).
class Flows::CircuitBreaker
  REASON = 'loop_suspected'.freeze

  def initialize(flow, conversation)
    @flow = flow
    @conversation = conversation
  end

  # Counts this start; false, with the flow paused, once it goes over a limit.
  def allow?
    if @conversation
      count = count!(format(Redis::RedisKeys::FLOW_STARTS_CONVERSATION, flow_id: @flow.id, conversation_id: @conversation.id))
      return trip('on one conversation', count) if count > conversation_limit
    end
    count = count!(format(Redis::RedisKeys::FLOW_STARTS, flow_id: @flow.id))
    return trip('in the account', count) if count > flow_limit

    true
  end

  private

  def count!(key)
    Redis::Alfred.incr(key).tap { |count| Redis::Alfred.expire(key, window.to_i) if count == 1 }
  end

  def trip(scope, count)
    error = CustomExceptions::FlowLoop.new(flow_id: @flow.id, account_id: @flow.account_id, count: count, scope: scope,
                                           minutes: window.in_minutes.to_i)
    Rails.logger.error("[Flows::CircuitBreaker] #{error.message}")
    ChatwootExceptionTracker.new(error, account: @flow.account).capture_exception
    @flow.auto_pause!(REASON)
    false
  end

  def conversation_limit
    ENV.fetch('FLOW_BREAKER_CONVERSATION_LIMIT', 20).to_i
  end

  def flow_limit
    ENV.fetch('FLOW_BREAKER_FLOW_LIMIT', 500).to_i
  end

  def window
    ENV.fetch('FLOW_BREAKER_WINDOW_MINUTES', 5).to_i.minutes
  end
end
