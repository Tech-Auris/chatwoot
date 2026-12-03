# Brings an account's Automations into Fluxos: each rule becomes a flow whose
# Início is an "Evento" trigger with the rule's event, conditions and wait, and
# whose "Ações" block runs the rule's actions in the same order. The rule row
# itself becomes the flow's hidden trigger rule (its only action starts the
# flow), so waits already armed on it (AutomationRulePendingExecution) still
# fire. Idempotent: a rule already linked to a flow is skipped. The rule as it was is kept in
# `flow_backup`, so Flows::AutomationRestorer can bring it back.
class Flows::AutomationMigrator
  BACKUP_ATTRIBUTES = %w[name description event_name conditions actions active execution_delay execution_delay_trigger].freeze

  def initialize(account, user: nil)
    @account = account
    @user = user
  end

  def perform
    I18n.with_locale(@account.locale.presence || I18n.default_locale) { migrate_all }
  end

  private

  def migrate_all
    report = { migrated: [], skipped: [] }
    @account.automation_rules.standalone.order(:id).find_each do |rule|
      flow = migrate(rule)
      next if flow.nil?

      report[:migrated] << { rule_id: rule.id, flow_id: flow.id, name: flow.name }
    rescue StandardError => e
      report[:skipped] << { rule_id: rule.id, name: rule.name, reason: e.message.truncate(200) }
    end
    report
  end

  # The rule row is locked and re-read: two migrations of the same account can run at once (the flag
  # turned on and a rule created right after, or two rules created in a row), and only one may move it.
  def migrate(rule)
    Flow.transaction do
      rule.lock!
      next if rule.flow_id.present?

      flow = @account.flows.create!(name: rule.name, description: rule.description, trigger: trigger(rule), draft_graph: graph(rule),
                                    created_by: @user, updated_by: @user)
      rule.files.each { |file| flow.files.attach(file.blob) }
      publish(flow, rule.active?)
      # Callbacks skipped on purpose: changing the actions would discard the waits already armed.
      rule.update_columns(flow_id: flow.id, flow_backup: rule.slice(*BACKUP_ATTRIBUTES).as_json, # rubocop:disable Rails/SkipsModelValidations
                          actions: [{ 'action_name' => 'start_flow', 'action_params' => [flow.id] }])
      flow
    end
  end

  def trigger(rule)
    Flow::DEFAULT_TRIGGER.merge('type' => 'event',
                                'event' => { 'event_name' => rule.event_name, 'conditions' => Array(rule.conditions),
                                             'execution_delay' => rule.execution_delay, 'execution_delay_trigger' => rule.execution_delay_trigger })
  end

  def graph(rule)
    graph = Flow.empty_graph
    actions = { 'id' => 'n_actions', 'type' => 'crm_action', 'position' => { 'x' => 320, 'y' => 0 },
                'data' => { 'name' => I18n.t('flows.migration.actions_name'), 'actions' => Array(rule.actions) } }
    finish = { 'id' => 'n_end', 'type' => 'end', 'position' => { 'x' => 640, 'y' => 0 }, 'data' => { 'message' => '', 'resolve' => false } }
    graph.merge('nodes' => graph['nodes'] + [actions, finish],
                'edges' => [{ 'id' => 'e_start', 'source' => 'start', 'sourceHandle' => 'out', 'target' => 'n_actions' },
                            { 'id' => 'e_actions', 'source' => 'n_actions', 'sourceHandle' => 'out', 'target' => 'n_end' }])
  end

  # Published without the trigger sync (the rule is linked right after, as it is).
  def publish(flow, active)
    version = flow.versions.create!(number: 1, graph: flow.draft_graph, trigger: flow.trigger, settings: flow.settings,
                                    published_by: @user, published_at: Time.current)
    flow.update_columns(published_version_id: version.id, status: Flow.statuses[active ? :active : :paused], # rubocop:disable Rails/SkipsModelValidations
                        activated_at: (Time.current if active))
  end
end
