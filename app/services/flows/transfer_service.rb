# Export, import and duplicate of flows (aurischat-flow JSON v1). The export
# carries the names of every record it points to; the import re-points them by
# id, else by name, and reports what it could not find. Imports never overwrite
# a flow; secret header values never leave the account.
class Flows::TransferService
  FORMAT = 'aurischat-flow'.freeze
  VERSION = 1
  TEMPLATES_PATH = Rails.root.join('config/flow_templates')

  def self.templates
    Dir[TEMPLATES_PATH.join('*.json')].map do |path|
      json = JSON.parse(File.read(path))
      { key: File.basename(path, '.json'), name: json['name'], description: json['description'] }
    end
  end

  def self.template(key)
    path = TEMPLATES_PATH.join("#{key}.json")
    JSON.parse(File.read(path)) if Flows::TransferService.templates.any? { |template| template[:key] == key.to_s } && File.exist?(path)
  end

  def initialize(account, user: nil)
    @account = account
    @user = user
  end

  def export(flow)
    payload = { 'trigger' => flow.trigger.deep_dup, 'settings' => flow.settings.deep_dup, 'graph' => Flows::SecretHeaders.strip(flow.draft_graph) }
    { 'format' => FORMAT, 'version' => VERSION, 'name' => flow.name, 'description' => flow.description,
      'references' => Flows::References.new(payload).names(@account) }.merge(payload)
  end

  # Returns [flow, unresolved].
  def import(json, name: nil) # rubocop:disable Metrics/CyclomaticComplexity
    json = json.to_h.deep_stringify_keys
    raise ArgumentError, 'invalid format' unless json['format'] == FORMAT && json['graph'].is_a?(Hash)

    payload = json.slice('trigger', 'settings', 'graph').deep_dup
    unresolved = Flows::References.new(payload).resolve!(@account, json['references'] || {})
    flow = @account.flows.create!(name: name.presence || json['name'].presence || 'Fluxo', description: json['description'],
                                  trigger: payload['trigger'] || {}, settings: payload['settings'] || {},
                                  draft_graph: Flows::SecretHeaders.strip(payload['graph']), created_by: @user, updated_by: @user)
    [flow, unresolved]
  end # rubocop:enable Metrics/CyclomaticComplexity

  def duplicate(flow)
    trigger = flow.trigger.deep_dup.merge('inbox_ids' => [])
    @account.flows.create!(name: I18n.t('flows.copy_of', name: flow.name), description: flow.description, trigger: trigger,
                           settings: flow.settings.deep_dup, draft_graph: flow.draft_graph.deep_dup, folder_id: flow.folder_id, tags: flow.tags,
                           secrets: flow.secrets, created_by: @user, updated_by: @user)
  end
end
