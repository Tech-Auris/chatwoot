# Runs a block with the flow as Current.executed_by, so the conversation events
# it causes carry the flow as `performed_by` (FlowClaimListener ignores the
# flow's own AI changes) and the activity messages name it ("Fluxo Triagem…").
module Flows::Actor
  def self.as(flow)
    previous = Current.executed_by
    Current.executed_by = flow
    yield
  ensure
    Current.executed_by = previous
  end
end
