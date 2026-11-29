# A conversation going through a flow version. At most one unfinished execution
# per conversation (partial unique index). `executing` is the runner's claim:
# a block is running and must not run twice, so a worker that dies there is
# never replayed (the sweep ends it with an error after STALE_EXECUTING_TIMEOUT).
# Waiting on the Secretária (`waiting_for: secretary`) the flow sends nothing:
# the AI is on and the Secretária conducts the conversation.
class FlowExecution < ApplicationRecord
  UNFINISHED_STATUSES = %w[running waiting executing].freeze
  STALE_EXECUTING_TIMEOUT = 15.minutes
  # A due time older than this (server down) ends the execution instead of firing late.
  DUE_WINDOW = 3.days

  END_STATUSES = {
    'stopped' => %w[stopped_manually flow_stopped flag_disabled expired],
    'failed' => %w[error loop_limit]
  }.freeze

  enum status: { running: 0, waiting: 1, executing: 2, completed: 3, stopped: 4, failed: 5 }

  belongs_to :account
  belongs_to :flow
  belongs_to :flow_version
  belongs_to :conversation
  belongs_to :contact
  belongs_to :replaced_by, class_name: 'FlowExecution', optional: true
  has_many :events, class_name: 'FlowExecutionEvent', dependent: :delete_all

  scope :unfinished, -> { where(status: UNFINISHED_STATUSES) }
  scope :finished, -> { where.not(status: UNFINISHED_STATUSES) }
  scope :due, lambda {
    now = Time.current
    waiting.where(due_at: ..now).or(waiting.where(reminder_due_at: ..now))
  }
  scope :stale_executing, -> { executing.where(updated_at: ...STALE_EXECUTING_TIMEOUT.ago) }

  def self.end_status_for(reason)
    END_STATUSES.find { |_status, reasons| reasons.include?(reason.to_s) }&.first || 'completed'
  end

  def unfinished?
    UNFINISHED_STATUSES.include?(status)
  end

  def with_secretary?
    waiting? && waiting_for == 'secretary'
  end

  def test?
    flow_version.test?
  end

  def answers
    context['answers'] ||= {}
  end

  def log!(kind, node: nil, **data)
    events.create!(account_id: account_id, conversation_id: conversation_id, kind: kind.to_s,
                   node_id: node&.dig('id'), node_type: node&.dig('type'), data: data)
  end

  def current_node
    return if current_node_id.blank?

    flow_version.node(current_node_id) || Flows::Runner.virtual_node(current_node_id)
  end

  def push_data
    { id: id, flow_id: flow_id, flow_name: flow.name, status: status, waiting_for: waiting_for }
  end

  def node_payload(node)
    node && { id: node['id'], type: node['type'], name: node.dig('data', 'name').presence }
  end

  def as_json_payload
    {
      id: id, flow_id: flow_id, flow_name: flow.name, flow_version_number: flow_version.number, test: test?,
      status: status, waiting_for: waiting_for, current_node: (node_payload(current_node) if unfinished?),
      next_on_transfer: (node_payload(flow_version.target_of(current_node_id, 'transferred')) if with_secretary?),
      due_at: due_at&.to_i, started_by: started_by, ended_reason: ended_reason,
      started_at: started_at.to_i, ended_at: ended_at&.to_i
    }
  end
end
