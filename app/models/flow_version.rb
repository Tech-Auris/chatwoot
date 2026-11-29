# An immutable snapshot of a flow's draft. A conversation runs the version it
# started on to the end, so editing and publishing never changes a conversation
# already inside the flow. `test` versions come from the editor's "Testar" and
# are never the flow's published version.
class FlowVersion < ApplicationRecord
  belongs_to :flow
  belongs_to :published_by, class_name: 'User', optional: true
  has_many :executions, class_name: 'FlowExecution', dependent: :destroy

  validates :number, presence: true

  before_update { raise ActiveRecord::ReadOnlyRecord if (changed - %w[updated_at]).any? }

  def node(id)
    nodes_by_id[id.to_s]
  end

  def nodes
    Array(graph['nodes'])
  end

  def start_node
    nodes.find { |node| node['type'] == 'start' }
  end

  # The node an output of a node leads to, or nil when the output is unconnected.
  def target_of(node_id, handle)
    edge = Array(graph['edges']).find { |e| e['source'] == node_id && e['sourceHandle'].to_s == handle.to_s }
    edge && node(edge['target'])
  end

  def connected?(node_id, handle)
    target_of(node_id, handle).present?
  end

  private

  def nodes_by_id
    @nodes_by_id ||= nodes.index_by { |node| node['id'].to_s }
  end
end
