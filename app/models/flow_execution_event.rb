# One line of a conversation's flow history ("Fluxo" panel). `data` keeps the
# names it shows, so the history survives the flow being edited or deleted.
# Purged after RETENTION by Flows::PurgeEventsJob.
class FlowExecutionEvent < ApplicationRecord
  RETENTION = 90.days

  belongs_to :flow_execution

  validates :kind, presence: true

  def as_json_payload
    { id: id, kind: kind, node_id: node_id, node_type: node_type, data: data, created_at: created_at.to_i }
  end
end
