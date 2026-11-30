# One line of a conversation's flow history ("Fluxo" panel). `data` keeps the
# names it shows, so the history survives the flow being edited or deleted.
# Purged after RETENTION by Flows::PurgeEventsJob.
# == Schema Information
#
# Table name: flow_execution_events
#
#  id                :bigint           not null, primary key
#  data              :jsonb            not null
#  kind              :string           not null
#  node_type         :string
#  created_at        :datetime         not null
#  account_id        :bigint           not null
#  conversation_id   :bigint           not null
#  flow_execution_id :bigint           not null
#  node_id           :string
#
# Indexes
#
#  index_flow_execution_events_on_created_at         (created_at)
#  index_flow_execution_events_on_flow_execution_id  (flow_execution_id)
#
class FlowExecutionEvent < ApplicationRecord
  RETENTION = 90.days

  belongs_to :flow_execution

  validates :kind, presence: true

  def as_json_payload
    { id: id, kind: kind, node_id: node_id, node_type: node_type, data: data, created_at: created_at.to_i }
  end
end
