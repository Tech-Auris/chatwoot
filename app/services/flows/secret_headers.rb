# Webhook header values marked as secret live encrypted in `flows.secrets`
# (keyed by header id), never in the graph: the API shows them as a mask and
# exports leave them blank.
module Flows::SecretHeaders
  module_function

  def each_secret(graph)
    Array(graph['nodes']).select { |node| node['type'] == 'webhook' }.each do |node|
      Array(node.dig('data', 'headers')).each { |header| yield header if header['secret'] }
    end
  end

  # Moves typed secret values from an incoming graph into the flow's secrets; the mask keeps the stored one.
  def absorb!(flow, graph)
    graph = graph.deep_stringify_keys
    secrets = flow.secret_values
    each_secret(graph) do |header|
      secrets[header['id'].to_s] = header['value'] unless header['value'].blank? || header['value'] == Flow::SECRET_MASK
      header['value'] = ''
    end
    flow.secret_values = secrets
    graph
  end

  def strip(graph)
    graph = (graph || {}).deep_dup.deep_stringify_keys
    each_secret(graph) { |header| header['value'] = '' }
    graph
  end

  def mask(flow, graph)
    graph = (graph || {}).deep_dup
    secrets = flow.secret_values
    each_secret(graph) { |header| header['value'] = Flow::SECRET_MASK if secrets[header['id'].to_s].present? }
    graph
  end
end
