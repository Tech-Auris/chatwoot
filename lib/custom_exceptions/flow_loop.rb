# A flow paused by Flows::CircuitBreaker: it started too often, most likely a loop between flows.
# Raised only to reach the exception tracker; the start is refused, never failed.
class CustomExceptions::FlowLoop < CustomExceptions::Base
  def message
    "Flow #{@data[:flow_id]} (account #{@data[:account_id]}) paused: #{@data[:count]} starts #{@data[:scope]} in #{@data[:minutes]} min"
  end
end
