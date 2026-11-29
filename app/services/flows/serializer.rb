# JSON of flows and executions for the dashboard (tmp contract: FlowSummary/Flow, FlowExecution).
module Flows::Serializer
  module_function

  def flows(flows)
    ids = flows.map(&:id)
    counts = FlowExecution.unfinished.where(flow_id: ids).group(:flow_id, Arel.sql("waiting_for = 'secretary'")).count
    live = flows.select(&:live?)
    flows.map { |flow| flow(flow, counts: counts, live: live) }
  end

  def flow(flow, counts: nil, live: nil, full: false) # rubocop:disable Metrics/AbcSize
    counts ||= FlowExecution.unfinished.where(flow_id: flow.id).group(:flow_id, Arel.sql("waiting_for = 'secretary'")).count
    live ||= flow.account.flows.live.to_a
    payload = {
      id: flow.id, name: flow.name, description: flow.description, status: flow.status, system_key: flow.system_key,
      trigger: flow.trigger, settings: flow.settings, published_version: version(flow.published_version),
      has_unpublished_changes: flow.unpublished_changes?, lock_version: flow.lock_version, nodes_count: flow.nodes_count,
      executions_in_progress_count: counts[[flow.id, false]].to_i + counts[[flow.id, nil]].to_i,
      executions_with_secretary_count: counts[[flow.id, true]].to_i,
      trigger_conflicts: conflicts(flow, live), created_by: user(flow.created_by), updated_by: user(flow.updated_by),
      activated_at: flow.activated_at&.to_i, created_at: flow.created_at.to_i, updated_at: flow.updated_at.to_i
    }
    payload[:draft_graph] = Flows::SecretHeaders.mask(flow, flow.draft_graph) if full
    payload
  end # rubocop:enable Metrics/AbcSize

  def version(version)
    version && { id: version.id, number: version.number, published_at: version.published_at.to_i }
  end

  def user(user)
    user && { id: user.id, name: user.name }
  end

  # Other live clinic flows with the same trigger type on a shared inbox (the default flow never conflicts).
  def conflicts(flow, live) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    return [] if flow.system? || !flow.live? || flow.trigger['type'] == 'manual'

    live.reject { |other| other.id == flow.id || other.system? || other.trigger['type'] != flow.trigger['type'] }
        .select { |other| inboxes_overlap?(flow.trigger, other.trigger) }
        .map { |other| { id: other.id, name: other.name } }
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def inboxes_overlap?(trigger, other)
    return true if trigger['inbox_scope'] == 'secretary' || other['inbox_scope'] == 'secretary'

    Array(trigger['inbox_ids']).map(&:to_i).intersect?(Array(other['inbox_ids']).map(&:to_i))
  end
end
