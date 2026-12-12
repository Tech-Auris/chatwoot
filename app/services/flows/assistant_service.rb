# The flow editor's AI assistant, on the account's own OpenAI key (Integrações → OpenAI). It
# explains the flow and its recent executions, and drafts a whole flow (graph and gatilho) when
# asked. A draft is only proposed: the editor shows it and the user applies it to the rascunho.
# The chat history lives in the editor; each call gets the messages so far, the current draft and
# the account's references (labels, teams, stages…) so the model never invents ids.
class Flows::AssistantService
  MODEL = 'gpt-4.1'.freeze
  HISTORY_SIZE = 20
  EXECUTIONS = 10
  EXECUTIONS_WITH_EVENTS = 3
  EVENTS_PER_EXECUTION = 30
  PROMPT = Rails.root.join('app/services/flows/assistant_prompt.md').read.freeze
  SCHEMA = {
    type: 'object',
    properties: { reply: { type: 'string' }, graph_json: { type: 'string' }, trigger_json: { type: 'string' } },
    required: %w[reply graph_json trigger_json],
    additionalProperties: false
  }.freeze

  FIXED_TYPES = %w[start settings].freeze
  HIDDEN_TYPES = %w[settings sticky].freeze
  PROPOSAL_SKIPS = %w[start settings sticky].freeze
  NODE_DEFAULTS = { 'position' => { 'x' => 0, 'y' => 0 }, 'data' => {} }.freeze

  Result = Struct.new(:reply, :graph, :trigger, :issues, :error, keyword_init: true)

  def self.api_key(account)
    account.hooks.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key').presence
  end

  def initialize(flow, messages:, graph: nil, trigger: nil)
    @flow = flow
    @messages = Array(messages).last(HISTORY_SIZE).map { |message| message.to_h.symbolize_keys.slice(:role, :content) }
    @graph = (graph.presence || flow.draft_graph).deep_stringify_keys
    @trigger = (trigger.presence || flow.trigger).deep_stringify_keys
  end

  def perform
    key = self.class.api_key(@flow.account)
    return Result.new(error: 'no_key') if key.blank?

    answer = ask(key)
    graph = parse(answer['graph_json'])
    trigger = parse(answer['trigger_json'])
    Result.new(reply: answer['reply'].to_s, graph: graph && normalize(graph), trigger: trigger, issues: graph ? issues(graph, trigger) : [])
  rescue RubyLLM::UnauthorizedError, RubyLLM::PaymentRequiredError, RubyLLM::ForbiddenError
    Result.new(error: 'key_refused')
  rescue RubyLLM::Error, JSON::ParserError => e
    Rails.logger.warn("[Flows::Assistant] flow #{@flow.id}: #{e.class} #{e.message}")
    Result.new(error: 'failed')
  end

  private

  def ask(key)
    Llm::Config.with_api_key(key) do |context|
      chat = context.chat(model: MODEL).with_instructions("#{PROMPT}\n\n#{context_text}").with_schema(SCHEMA)
      @messages[0...-1].each { |message| chat.add_message(role: message[:role].to_sym, content: message[:content].to_s) }
      content = chat.ask(@messages.last[:content].to_s).content
      content.is_a?(Hash) ? content.stringify_keys : JSON.parse(content.to_s)
    end
  end

  def parse(text)
    return if text.blank?

    value = JSON.parse(text)
    value.is_a?(Hash) ? value : nil
  end

  # The fixed Início and Configurações stay as they are; the notes on the canvas are kept by the editor.
  def normalize(graph)
    nodes = Array(graph['nodes']).reject { |node| PROPOSAL_SKIPS.include?(node['type']) }
    nodes = (fixed_nodes + nodes).map { |node| NODE_DEFAULTS.merge(node.compact) }
    { 'nodes' => nodes, 'edges' => Array(graph['edges']) }
  end

  def fixed_nodes
    fixed = Array(@graph['nodes']).select { |node| FIXED_TYPES.include?(node['type']) }
    fixed.any? { |node| node['type'] == 'start' } ? fixed : Flow.empty_graph['nodes']
  end

  def issues(graph, trigger)
    draft = Flow.new(id: @flow.id, account: @flow.account, trigger: @flow.trigger.deep_merge(trigger || @trigger))
    Flows::GraphValidator.new(draft, normalize(graph)).errors
  end

  def context_text
    <<~TEXT
      ## Fluxo aberto
      #{JSON.generate(flow: { name: @flow.name, description: @flow.description, status: @flow.status, trigger: @trigger },
                      graph: { nodes: Array(@graph['nodes']).reject { |node| HIDDEN_TYPES.include?(node['type']) }
                                                               .map { |node| node.except('position', 'width', 'height') },
                               edges: Array(@graph['edges']).map { |edge| edge.slice('source', 'sourceHandle', 'target') } })}

      ## Execuções recentes (mais novas primeiro)
      #{JSON.generate(executions)}

      ## Referências da conta
      #{JSON.generate(references)}
    TEXT
  end

  def executions
    recent = @flow.executions.order(started_at: :desc).limit(EXECUTIONS).includes(:flow, :flow_version).to_a
    with_events = recent.reject(&:completed?).first(EXECUTIONS_WITH_EVENTS).map(&:id)
    recent.map do |execution|
      payload = execution.as_json_payload.slice(:id, :status, :waiting_for, :current_node, :started_by, :ended_reason, :started_at, :ended_at)
      next payload unless with_events.include?(execution.id)

      events = execution.events.order(:created_at).last(EVENTS_PER_EXECUTION)
      payload.merge(events: events.map { |event| event.as_json_payload.slice(:kind, :node_id, :node_type, :data) })
    end
  end

  def references # rubocop:disable Metrics/AbcSize
    account = @flow.account
    {
      labels: account.labels.pluck(:title),
      teams: pairs(account.teams), agents: pairs(account.users), audiences: pairs(account.audiences),
      flows: pairs(account.flows.kept.where(archived_at: nil).where.not(id: @flow.id)),
      inboxes: account.inboxes.pluck(:id, :name, :channel_type).map { |id, name, type| { id: id, name: name, channel: type } },
      funnel_stages: pairs(FunnelStage.where(active: true).order(:position)),
      pipelines: account.pipelines.includes(:stages).map { |pipeline| { name: pipeline.name, stages: pairs(pipeline.stages) } },
      custom_attributes: account.custom_attribute_definitions.pluck(:attribute_key, :attribute_display_name, :attribute_model)
                                .map { |key, name, model| { key: key, name: name, model: model } }
    }
  end

  def pairs(scope)
    scope.pluck(:id, :name).map { |id, name| { id: id, name: name } }
  end
end
