# Builds and publishes flows for the flow builder specs.
module FlowHelpers
  # nodes: [{ id:, type:, data: }]; edges: [[source, handle, target]].
  def flow_graph(nodes, edges)
    graph = Flow.empty_graph
    graph['nodes'] += nodes.map do |node|
      { 'id' => node[:id], 'type' => node[:type], 'position' => (node[:position] || { x: 0, y: 0 }).stringify_keys,
        'data' => (node[:data] || {}).deep_stringify_keys }
    end
    graph['edges'] = edges.map do |source, handle, target|
      { 'id' => "e_#{source}_#{handle}", 'source' => source, 'sourceHandle' => handle, 'target' => target }
    end
    graph
  end

  def published_flow(account:, nodes:, edges:, status: :active, **attributes)
    flow = create(:flow, account: account, trigger: attributes[:trigger] || {}, settings: attributes[:settings] || {},
                         draft_graph: flow_graph(nodes, edges))
    result = Flows::PublishService.new(flow).perform
    raise "invalid test flow: #{result.errors}" unless result.success?

    flow.update!(status: status)
    flow.reload
  end

  def enable_flow_builder(account)
    account.enable_features!('flow_builder')
    account.reload
  end

  def run_flow_jobs
    loop do
      jobs = ActiveJob::Base.queue_adapter.enqueued_jobs.select { |job| job['job_class'] == 'Flows::RunJob' }
      break if jobs.empty?

      ActiveJob::Base.queue_adapter.enqueued_jobs -= jobs
      jobs.each { |job| Flows::RunJob.perform_now(*ActiveJob::Arguments.deserialize(job['arguments'])) }
    end
  end
end

RSpec.configure do |config|
  config.include FlowHelpers
end
