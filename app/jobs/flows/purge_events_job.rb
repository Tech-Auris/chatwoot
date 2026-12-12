# Daily: the flow history keeps 90 days (the conversation's messages stay).
class Flows::PurgeEventsJob < ApplicationJob
  queue_as :purgable

  def perform
    FlowExecutionEvent.where(created_at: ...FlowExecutionEvent::RETENTION.ago).in_batches(of: 5000).delete_all
  end
end
