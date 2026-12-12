# Every account record a flow points to (inboxes, teams, agents, labels,
# funnel and pipeline stages, flows called by "Executar fluxo"), so an export can carry their names and an import
# into another account can re-point them by id, else by name.
class Flows::References
  MODELS = {
    'inbox' => ->(account) { account.inboxes }, 'team' => ->(account) { account.teams },
    'agent' => ->(account) { account.users }, 'label' => ->(account) { account.labels },
    'flow' => ->(account) { account.flows.kept }, 'audience' => ->(account) { account.audiences },
    'funnel_stage' => ->(_account) { FunnelStage.all },
    'pipeline_stage' => ->(account) { PipelineStage.joins(:pipeline).where(pipelines: { account_id: account.id }) }
  }.freeze
  NAME_COLUMNS = { 'label' => :title }.freeze
  STAGE_ACTIONS = { 'move_to_funnel_stage' => 'funnel_stage', 'move_to_pipeline_stage' => 'pipeline_stage' }.freeze
  LIST_RULE_TYPES = %w[inbox funnel_stage pipeline_stage].freeze

  def initialize(payload)
    @payload = payload # { 'trigger' => …, 'settings' => …, 'graph' => … }, edited in place
  end

  # Yields kind, id and a setter for each reference.
  def each_ref(&)
    trigger_refs(&)
    settings_refs(&)
    Array(@payload.dig('graph', 'nodes')).each { |node| node_refs(node['data'] || {}, node['type'], &) }
  end

  def names(account)
    collected = Hash.new { |hash, kind| hash[kind] = Set.new }
    each_ref { |kind, id, _| collected[kind] << id.to_i if id.present? }
    collected.to_h do |kind, ids|
      [kind, scope(account, kind).where(id: ids.to_a).pluck(:id, name_column(kind)).to_h.transform_keys(&:to_s)]
    end
  end

  # Re-points references to `account`; returns what could not be resolved.
  def resolve!(account, names)
    unresolved = []
    each_ref do |kind, id, setter|
      next if id.blank?

      found = resolve_one(account, kind, id, names.dig(kind, id.to_s))
      setter.call(found)
      unresolved << { kind: kind, id: id, name: names.dig(kind, id.to_s) } if found.nil?
    end
    compact_lists!(@payload)
    unresolved.uniq
  end

  private

  # Unresolved list entries became nil; drop them.
  def compact_lists!(value) # rubocop:disable Metrics/CyclomaticComplexity
    case value
    when Hash then value.each_value { |nested| compact_lists!(nested) }
    when Array
      value.compact! if value.all? { |item| item.nil? || item.is_a?(Integer) || item.is_a?(String) }
      value.each { |nested| compact_lists!(nested) }
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def resolve_one(account, kind, id, name)
    records = scope(account, kind)
    by_id = records.find_by(id: id)
    return by_id.id if by_id && (name.nil? || by_id.public_send(name_column(kind)) == name)

    name.present? ? records.find_by(name_column(kind) => name)&.id : by_id&.id
  end

  def scope(account, kind)
    MODELS.fetch(kind).call(account)
  end

  def name_column(kind)
    NAME_COLUMNS.fetch(kind, :name)
  end

  def list_refs(container, key, kind)
    return if container.nil? || !container[key].is_a?(Array)

    container[key].each_with_index do |id, index|
      yield kind, id, ->(value) { container[key][index] = value }
    end
  end

  def value_ref(container, key, kind)
    return if container.nil? || container[key].blank?

    yield kind, container[key], ->(value) { container[key] = value }
  end

  def trigger_refs(&)
    trigger = @payload['trigger'] || {}
    list_refs(trigger, 'inbox_ids', 'inbox', &)
    exclude = trigger['exclude'] || {}
    list_refs(exclude, 'label_ids', 'label', &)
    list_refs(exclude, 'funnel_stage_ids', 'funnel_stage', &)
    list_refs(exclude, 'pipeline_stage_ids', 'pipeline_stage', &)
  end

  def settings_refs(&)
    settings = @payload['settings'] || {}
    value_ref(settings.dig('no_reply', 'fallback'), 'team_id', 'team', &)
    value_ref(settings['stop_action'], 'team_id', 'team', &)
  end

  def node_refs(data, type, &) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    case type
    when 'transfer'
      value_ref(data, 'team_id', 'team', &)
      value_ref(data, 'agent_id', 'agent', &)
    when 'template', 'message' then value_ref(data, 'inbox_id', 'inbox', &)
    when 'subflow' then value_ref(data, 'flow_id', 'flow', &)
    when 'audience' then audience_refs(data, &)
    when 'crm_action'
      Array(data['actions']).each do |action|
        kind = STAGE_ACTIONS[action['action_name']]
        params = action['action_params']
        yield kind, params.first, ->(value) { params[0] = value } if kind && params.is_a?(Array) && params.first.present?
      end
    when 'condition'
      Array(data['branches']).flat_map { |branch| Array(branch['rules']) }.each do |rule|
        list_refs(rule, 'values', rule['attribute_type'], &) if LIST_RULE_TYPES.include?(rule['attribute_type'])
      end
    end
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def audience_refs(data, &)
    list_refs(data, 'audience_ids', 'audience', &)
    list_refs(data, 'only_label_ids', 'label', &)
    list_refs(data, 'except_label_ids', 'label', &)
  end
end
