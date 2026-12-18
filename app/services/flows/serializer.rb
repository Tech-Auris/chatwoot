# JSON of flows and executions for the dashboard (tmp contract: FlowSummary/Flow, FlowExecution).
module Flows::Serializer
  module_function

  def flows(flows)
    counts = FlowExecution.unfinished.where(flow_id: flows.map(&:id)).group(:flow_id, Arel.sql("waiting_for = 'secretary'")).count
    flows.map { |flow| flow(flow, counts: counts) }
  end

  def flow(flow, counts: nil, full: false) # rubocop:disable Metrics/AbcSize
    counts ||= FlowExecution.unfinished.where(flow_id: flow.id).group(:flow_id, Arel.sql("waiting_for = 'secretary'")).count
    payload = {
      id: flow.id, name: flow.name, description: flow.description, status: flow.status, folder_id: flow.folder_id, tags: flow.tags,
      trigger: flow.trigger, settings: flow.settings, published_version: version(flow.published_version),
      has_unpublished_changes: flow.unpublished_changes?, lock_version: flow.lock_version, nodes_count: flow.nodes_count,
      executions_in_progress_count: counts[[flow.id, false]].to_i + counts[[flow.id, nil]].to_i,
      executions_with_secretary_count: counts[[flow.id, true]].to_i,
      webhook_url: webhook_url(flow), created_by: user(flow.created_by), updated_by: user(flow.updated_by),
      activated_at: flow.activated_at&.to_i, archived_at: flow.archived_at&.to_i, created_at: flow.created_at.to_i, updated_at: flow.updated_at.to_i,
      auto_paused_at: flow.auto_paused_at&.to_i, auto_paused_reason: flow.auto_paused_reason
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

  def webhook_url(flow)
    return unless flow.trigger['type'] == 'webhook'

    "#{ENV.fetch('FRONTEND_URL', '')}/webhooks/flows/#{flow.webhook_token}"
  end
end
