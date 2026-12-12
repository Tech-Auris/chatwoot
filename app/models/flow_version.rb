# An immutable snapshot of a flow's draft. A conversation runs the version it
# started on to the end, so editing and publishing never changes a conversation
# already inside the flow. `test` versions come from the editor's "Testar" and
# are never the flow's published version.
# == Schema Information
#
# Table name: flow_versions
#
#  id              :bigint           not null, primary key
#  graph           :jsonb            not null
#  number          :integer          not null
#  published_at    :datetime
#  settings        :jsonb            not null
#  test            :boolean          default(FALSE), not null
#  trigger         :jsonb            not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  flow_id         :bigint           not null
#  published_by_id :bigint
#
# Indexes
#
#  index_flow_versions_on_flow_id  (flow_id)
#
class FlowVersion < ApplicationRecord
  NOT_INSTANT_TYPES = %w[webhook subflow audience].freeze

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

  # Runs start to end without stopping: no block that waits (reply, time, Secretária) or calls out
  # (webhook, another flow, Público). Such a run can go inline (Flows::StartService `inline:`).
  def instant?
    nodes.none? { |node| Flows::GraphValidator.waits?(node) || NOT_INSTANT_TYPES.include?(node['type']) }
  end

  def start_node
    nodes.find { |node| node['type'] == 'start' }
  end

  # The node an output of a node leads to, or nil when the output is unconnected.
  def target_of(node_id, handle)
    targets_of(node_id, handle).first
  end

  # Every block an output leads to, top to bottom on the canvas (more than one only in the
  # parallel paths of a "Uma execução só" flow).
  def targets_of(node_id, handle)
    Array(graph['edges']).select { |e| e['source'] == node_id && e['sourceHandle'].to_s == handle.to_s }
                         .filter_map { |e| node(e['target']) }
                         .sort_by { |target| [target.dig('position', 'y').to_f, target.dig('position', 'x').to_f] }
  end

  def connected?(node_id, handle)
    target_of(node_id, handle).present?
  end

  private

  def nodes_by_id
    @nodes_by_id ||= nodes.index_by { |node| node['id'].to_s }
  end
end
