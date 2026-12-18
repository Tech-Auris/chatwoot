# Runs a block with the flow as Current.executed_by, so the conversation events
# it causes carry the flow as `performed_by` (FlowClaimListener ignores the
# flow's own AI changes) and the activity messages name it ("Fluxo Triagem…").
# They also carry the run's place in a chain of flows (Current.flow_chain_depth,
# copied into every event by Dispatcher): a flow started by a person or a
# patient is 1, a flow started by the change of a flow of depth 1 is 2, and a
# change made at CHAIN_LIMIT starts no flow (Flows::StartService).
module Flows::Actor
  CHAIN_LIMIT = 2

  def self.as(flow, depth: 1)
    previous = [Current.executed_by, Current.flow_chain_depth]
    Current.executed_by = flow
    Current.flow_chain_depth = depth
    yield
  ensure
    Current.executed_by, Current.flow_chain_depth = previous
  end
end
