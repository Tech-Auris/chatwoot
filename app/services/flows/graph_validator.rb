# rubocop:disable Metrics/ClassLength
# Server side of the editor's "Avisos": errors block publishing, warnings
# don't. Mirrors app/javascript/.../settings/flows/editor/graphValidator.js.
# Issues are hashes: { level, code, node_id, handle, field, kind }.
class Flows::GraphValidator
  FIXED_TYPES = %w[start settings].freeze
  # Canvas notes: never connected, never run.
  NOTE_TYPES = %w[sticky].freeze
  NOT_RUN_TYPES = (FIXED_TYPES + NOTE_TYPES).freeze
  REPLY_TYPES = %w[question menu template].freeze
  KNOWN_TYPES = (NOT_RUN_TYPES + Flows::Runner::HANDLERS.keys).uniq.freeze
  MAX_WAIT = 30.days
  WAIT_UNITS = { 'minutes' => 1.minute, 'hours' => 1.hour, 'days' => 1.day }.freeze

  def initialize(flow, graph = nil)
    @flow = flow
    @graph = (graph || flow.draft_graph || {}).deep_stringify_keys
    @nodes = Array(@graph['nodes'])
    @edges = Array(@graph['edges'])
  end

  def errors
    issues.select { |issue| issue[:level] == 'error' }
  end

  def warnings
    issues.select { |issue| issue[:level] == 'warning' }
  end

  # A template without quick-reply buttons only sends: it neither waits nor takes the conversation over.
  def self.waits_for_reply?(node)
    REPLY_TYPES.include?(node&.dig('type')) && (node['type'] != 'template' || node.dig('data', 'buttons').present?)
  end

  def self.waits?(node)
    waits_for_reply?(node) || %w[wait secretary].include?(node&.dig('type'))
  end

  # Output handles of a node: [[handle, optional?], ...].
  def self.outputs(node) # rubocop:disable Metrics/CyclomaticComplexity
    data = node['data'] || {}
    case node['type']
    when 'start', 'message', 'crm_action' then [['out', false]]
    when 'template' then data['buttons'].present? ? option_outputs(data['buttons']) : [['out', false]]
    when 'question' then [['answered', false], ['invalid', false], ['no_reply', true]]
    when 'menu' then option_outputs(data['options'])
    when 'condition' then Array(data['branches']).map { |branch| ["branch_#{branch['id']}", false] } + [['else', false]]
    when 'schedule' then schedule_outputs(data)
    when 'wait' then [['timeout', false], ['replied', true]]
    when 'webhook' then [['success', false], ['failure', false]]
    when 'secretary' then [['transferred', true]]
    when 'subflow' then [['done', false], ['failed', false]]
    when 'audience' then [['out', false], ['empty', true]]
    else []
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def self.option_outputs(options)
    Array(options).map { |option| ["opt_#{option['id']}", false] } + [['invalid', false], ['no_reply', true]]
  end

  def self.schedule_outputs(data)
    return [['open', false], ['closed', false]] if data['mode'] == 'inbox_hours'

    Array(data['ranges']).map { |range| ["range_#{range['id']}", false] } + [['default', false]]
  end

  private

  def issues
    @issues ||= begin
      @issues_acc = []
      check_structure
      @nodes.each { |node| check_node(node) }
      check_cycles
      check_reachability
      check_flow_warnings
      @issues_acc
    end
  end

  def add(level, code, node: nil, **extra)
    @issues_acc << { level: level, code: code, node_id: node&.dig('id'), handle: nil, field: nil, kind: nil }.merge(extra)
  end

  def check_structure
    add('error', 'missing_start') if @nodes.none? { |node| node['type'] == 'start' }
    check_trigger
    add('error', 'too_many_nodes') if @nodes.count { |node| NOT_RUN_TYPES.exclude?(node['type']) } > Flow::MAX_NODES
  end

  def check_node(node)
    return add('error', 'required_field', node: node, field: 'type') unless KNOWN_TYPES.include?(node['type'])
    return if wrong_run_mode?(node)

    check_outputs(node)
    send("check_#{node['type']}", node, node['data'] || {}) if respond_to?("check_#{node['type']}", true)
  end

  def required(node, field, present)
    add('error', 'required_field', node: node, field: field) unless present
  end

  def check_message(node, data)
    balloons = Array(data['messages'])
    required(node, 'messages', balloons.size.between?(1, 5) && balloons.all? { |b| b['content'].present? || b['blob_id'].present? })
  end

  def check_question(node, data)
    required(node, 'content', data['content'].present?)
    target = data['target'] || {}
    required(node, 'target', target['type'].present?)
    check_attribute(node, target) if %w[contact_attribute conversation_attribute].include?(target['type'])
  end

  def check_menu(node, data)
    options = Array(data['options'])
    required(node, 'content', data['content'].present?)
    required(node, 'options', options.size.between?(1, 10) && options.all? { |option| option['title'].present? })
  end

  def check_template(node, data)
    required(node, 'template_name', data['template_name'].present?)
    add('warning', 'template_not_approved', node: node) if data['template_name'].present? && !template_approved?(data)
  end

  def check_condition(node, data)
    branches = Array(data['branches'])
    required(node, 'branches', branches.size.between?(1, 5) && branches.all? { |branch| Array(branch['rules']).any? })
  end

  def check_wait(node, data)
    return unless data['mode'].blank? || data['mode'] == 'duration'

    duration = data['amount'].to_i * WAIT_UNITS.fetch(data['unit'].to_s, 1.minute)
    required(node, 'amount', duration.positive?)
    add('error', 'wait_too_long', node: node) if duration > MAX_WAIT
  end

  def check_crm_action(node, data)
    actions = Array(data['actions'])
    required(node, 'actions', actions.any?)
    actions.each do |action|
      case action['action_name']
      when 'move_to_funnel_stage'
        reference(node, 'funnel_stage', FunnelStage.exists?(id: Array(action['action_params']).first))
      when 'move_to_pipeline_stage'
        reference(node, 'pipeline_stage',
                  PipelineStage.joins(:pipeline).exists?(id: Array(action['action_params']).first, pipelines: { account_id: account.id }))
      end
    end
  end

  def check_webhook(node, data)
    add('error', 'invalid_url', node: node, field: 'url') unless safe_url?(data['url'].to_s)
  end

  # Parallel paths (one output to several blocks) only in a run without conversation: a run that
  # talks to the patient follows one path.
  def check_outputs(node)
    self.class.outputs(node).each do |handle, optional|
      add('error', 'missing_edge', node: node, handle: handle) unless optional || connected?(node['id'], handle)
      add('error', 'parallel_paths', node: node, handle: handle) if !once? && targets(node['id'], handle) > 1
    end
  end

  def targets(id, handle)
    @edges.count { |edge| edge['source'] == id && edge['sourceHandle'].to_s == handle && node_by_id.key?(edge['target']) }
  end

  # A run without contact only takes blocks that need none; the Público only exists there.
  def wrong_run_mode?(node)
    code = if once? then ('needs_contact' if Flows::RunMode::ONCE_TYPES.exclude?(node['type']))
           elsif node['type'] == 'audience' then 'needs_single_run'
           end
    add('error', code, node: node) if code
    code.present?
  end

  def check_audience(node, data)
    ids = Array(data['audience_ids'])
    required(node, 'audience_ids', ids.any?)
    reference(node, 'audience', account.audiences.where(id: ids).count == ids.uniq.size) if ids.any?
  end

  def once?
    @once = Flows::RunMode.once?(@flow.trigger) if @once.nil?
    @once
  end

  # A published flow of the account other than this one (a flow calling itself never ends).
  def check_subflow(node, data)
    required(node, 'flow_id', data['flow_id'].present?)
    return if data['flow_id'].blank?

    called = account.flows.kept.where(archived_at: nil).where.not(published_version_id: nil).find_by(id: data['flow_id'])
    reference(node, 'flow', called.present? && called.id != @flow.id)
  end

  def check_transfer(node, data)
    required(node, 'team_id', data['team_id'].present? || data['agent_id'].present?)
    reference(node, 'team', account.teams.exists?(id: data['team_id'])) if data['team_id'].present?
    reference(node, 'agent', account.users.exists?(id: data['agent_id'])) if data['agent_id'].present?
  end

  def reference(node, kind, exists)
    add('error', 'missing_reference', node: node, kind: kind) unless exists
  end

  def check_attribute(node, target)
    model = target['type'] == 'contact_attribute' ? 'contact_attribute' : 'conversation_attribute'
    required(node, 'target', target['key'].present?)
    return if target['key'].blank?

    reference(node, 'attribute', account.custom_attribute_definitions.exists?(attribute_key: target['key'], attribute_model: model))
  end

  def safe_url?(url) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    uri = URI.parse(url.strip)
    return false unless uri.is_a?(URI::HTTPS) && uri.host.present?
    return true if url.include?('{{')

    host = uri.host.downcase
    return false if host == 'localhost' || host.end_with?('.localhost', '.internal', '.local')

    ip = IPAddr.new(host)
    !(ip.private? || ip.loopback? || ip.link_local? || host == '0.0.0.0')
  rescue IPAddr::InvalidAddressError
    true
  rescue URI::InvalidURIError
    false
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  # Strongly connected components (Tarjan); a cycle with no block that waits would loop forever.
  def check_cycles
    tarjan.each do |component|
      next if component.size == 1 && !self_loop?(component.first)
      next if component.any? { |id| self.class.waits?(node_by_id[id]) }

      add('error', 'cycle_without_wait', node: node_by_id[component.first])
    end
  end

  def tarjan # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength,Metrics/PerceivedComplexity
    index = 0
    stack = []
    indexes = {}
    lowlinks = {}
    on_stack = {}
    components = []
    strongconnect = lambda do |id|
      indexes[id] = lowlinks[id] = index
      index += 1
      stack.push(id)
      on_stack[id] = true
      successors(id).each do |next_id|
        if !indexes.key?(next_id)
          strongconnect.call(next_id)
          lowlinks[id] = [lowlinks[id], lowlinks[next_id]].min
        elsif on_stack[next_id]
          lowlinks[id] = [lowlinks[id], indexes[next_id]].min
        end
      end
      if lowlinks[id] == indexes[id]
        component = []
        loop do
          member = stack.pop
          on_stack[member] = false
          component << member
          break if member == id
        end
        components << component
      end
    end
    node_by_id.each_key { |id| strongconnect.call(id) unless indexes.key?(id) }
    components
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength,Metrics/PerceivedComplexity

  def check_reachability
    reachable = reachable_ids
    @nodes.each do |node|
      add('warning', 'no_reply_default', node: node, handle: 'no_reply') if self.class.waits_for_reply?(node) && !connected?(node['id'], 'no_reply')
      next if NOT_RUN_TYPES.include?(node['type']) || reachable.include?(node['id'])

      add('warning', 'unreachable', node: node)
    end
  end

  OUTBOUND_TRIGGERS = %w[manual event pipeline_stage scheduled webhook].freeze

  # A run not started by the patient may be outside the WhatsApp 24 h window.
  def check_flow_warnings
    first = node_by_id[successors('start').first]
    return unless OUTBOUND_TRIGGERS.include?(@flow.trigger['type']) && REPLY_TYPES.include?(first&.dig('type')) && first['type'] != 'template'

    add('warning', 'automation_without_template', node: first)
  end

  def check_trigger # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    trigger = @flow.trigger || {}
    add('error', 'invalid_trigger', field: 'type') unless Flow::TRIGGER_TYPES.include?(trigger['type'])
    case trigger['type']
    when 'event'
      Flows::TriggerRuleSync.errors_for(@flow, trigger).each { |message| add('error', 'invalid_trigger', field: 'event', kind: message) }
    when 'scheduled' then check_trigger_schedule(trigger['schedule'] || {}, once: Flows::RunMode.once?(trigger))
    when 'pipeline_stage' then add('error', 'invalid_trigger', field: 'pipeline_stage_ids') if Array(trigger['pipeline_stage_ids']).empty?
    when 'keyword' then add('error', 'invalid_trigger', field: 'keywords') if Array(trigger['keywords']).compact_blank.empty?
    end
  end # rubocop:enable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  # A run without contact ("Uma execução só") takes its list from a Público block, not the schedule.
  def check_trigger_schedule(schedule, once:)
    add('error', 'invalid_trigger', field: 'schedule.time') unless schedule['time'].to_s.match?(/\A\d{2}:\d{2}\z/)
    add('error', 'invalid_trigger', field: 'schedule.days') if Array(schedule['days']).empty?
    audience = %w[label_ids funnel_stage_ids pipeline_stage_ids].sum { |key| Array(schedule[key]).size }
    add('error', 'invalid_trigger', field: 'schedule.audience') if audience.zero? && !once
  end

  def reachable_ids
    @reachable_ids ||= begin
      seen = Set.new
      queue = @nodes.select { |node| node['type'] == 'start' }.pluck('id')
      until queue.empty?
        id = queue.shift
        next if seen.include?(id)

        seen << id
        queue.concat(successors(id))
      end
      seen
    end
  end

  def successors(id)
    @edges.select { |edge| edge['source'] == id }.pluck('target').select { |target| node_by_id.key?(target) }
  end

  def self_loop?(id)
    successors(id).include?(id)
  end

  def connected?(id, handle)
    @edges.any? { |edge| edge['source'] == id && edge['sourceHandle'].to_s == handle && node_by_id.key?(edge['target']) }
  end

  def node_by_id
    @node_by_id ||= @nodes.index_by { |node| node['id'] }
  end

  def template_approved?(data)
    inboxes = account.inboxes.where(channel_type: 'Channel::Whatsapp').includes(:channel)
    inboxes = inboxes.where(id: data['inbox_id']) if data['inbox_id'].present?
    inboxes.any? do |inbox|
      Array(inbox.channel.message_templates).any? { |t| t['name'] == data['template_name'] && t['status'].to_s.casecmp('approved').zero? }
    end
  end

  def account
    @flow.account
  end
end
# rubocop:enable Metrics/ClassLength
