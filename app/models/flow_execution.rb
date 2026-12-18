# A run of a flow version for a contact (and its conversation, when there is
# one). Runs are background work, like the Automations, and several can run on
# the same conversation. A run only *takes over* the conversation (`takeover`,
# the AI off) when it reaches a block that talks to the patient and waits for
# the answer; at most one run holds a conversation (partial unique index), so
# two bots never answer. `executing` is the runner's claim: a block is running
# and must not run twice, so a worker that dies there is never replayed (the
# sweep ends it with an error after STALE_EXECUTING_TIMEOUT). Waiting on the
# Secretária (`waiting_for: secretary`) the AI is on and the flow sends nothing.
# == Schema Information
#
# Table name: flow_executions
#
#  id                :bigint           not null, primary key
#  ai_enabled_before :boolean          default(TRUE), not null
#  attempts          :integer          default(0), not null
#  context           :jsonb            not null
#  due_at            :datetime
#  ended_at          :datetime
#  ended_reason      :string
#  reminder_due_at   :datetime
#  started_at        :datetime         not null
#  started_by        :string           not null
#  status            :integer          default("running"), not null
#  takeover          :boolean          default(FALSE), not null
#  waiting_for       :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  contact_id        :bigint
#  conversation_id   :bigint
#  current_node_id   :string
#  flow_id           :bigint           not null
#  flow_version_id   :bigint           not null
#  last_message_id   :bigint
#
# Indexes
#
#  index_flow_executions_on_account_id                             (account_id)
#  index_flow_executions_on_contact_id_and_flow_id_and_started_at  (contact_id,flow_id,started_at)
#  index_flow_executions_on_conversation_id_and_started_at         (conversation_id,started_at)
#  index_flow_executions_on_flow_id_and_status                     (flow_id,status)
#  index_flow_executions_on_flow_version_id                        (flow_version_id)
#  index_flow_executions_on_status_and_due_at                      (status,due_at)
#  index_flow_executions_on_status_and_reminder_due_at             (status,reminder_due_at)
#  uniq_flow_executions_takeover_conversation                      (conversation_id) UNIQUE WHERE (takeover AND (status = ANY (ARRAY[0, 1, 2])))
#
class FlowExecution < ApplicationRecord
  UNFINISHED_STATUSES = %w[running waiting executing].freeze
  STALE_EXECUTING_TIMEOUT = 15.minutes
  # A due time older than this (server down) ends the execution instead of firing late.
  DUE_WINDOW = 3.days

  END_STATUSES = {
    'stopped' => %w[stopped_manually flow_stopped flag_disabled expired busy],
    'failed' => %w[error loop_limit ended_with_error]
  }.freeze

  enum status: { running: 0, waiting: 1, executing: 2, completed: 3, stopped: 4, failed: 5 }

  belongs_to :account
  belongs_to :flow
  belongs_to :flow_version
  belongs_to :conversation, optional: true
  belongs_to :contact, optional: true
  has_many :events, class_name: 'FlowExecutionEvent', dependent: :delete_all

  scope :unfinished, -> { where(status: UNFINISHED_STATUSES) }
  # The runs a conversation shows as its flow: the one holding it, or one parked on the Secretária.
  scope :conversational, -> { unfinished.where("flow_executions.takeover OR flow_executions.waiting_for = 'secretary'") }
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

  # Its place in a chain of flows triggering each other (Flows::Actor).
  def chain_depth
    context['chain_depth'] || 1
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
    { id: id, flow_id: flow_id, flow_name: flow.name, status: status, waiting_for: waiting_for, takeover: takeover }
  end

  def node_payload(node)
    node && { id: node['id'], type: node['type'], name: node.dig('data', 'name').presence }
  end

  def as_json_payload # rubocop:disable Metrics/AbcSize
    {
      id: id, flow_id: flow_id, flow_name: flow.name, flow_version_number: flow_version.number, test: test?,
      status: status, waiting_for: waiting_for, takeover: takeover, current_node: (node_payload(current_node) if unfinished?),
      next_on_transfer: (node_payload(flow_version.target_of(current_node_id, 'transferred')) if with_secretary?),
      due_at: due_at&.to_i, started_by: started_by, ended_reason: ended_reason,
      started_at: started_at.to_i, ended_at: ended_at&.to_i
    }
  end # rubocop:enable Metrics/AbcSize
end
