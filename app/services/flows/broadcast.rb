# Tells the dashboards watching a conversation that its flow state changed
# (`flow_execution.updated`, via ActionCableListener), so the header badge and
# the "Fluxo" panel refresh without reloading.
module Flows::Broadcast
  def self.perform(conversation)
    Rails.configuration.dispatcher.sync_dispatcher.dispatch(Events::Types::FLOW_EXECUTION_UPDATED, Time.zone.now, conversation: conversation)
  end
end
