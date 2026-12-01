# Keeps a flow's hidden trigger rule in step with its published "Evento" trigger: the event, the
# conditions and the wait run through the Automations engine (AutomationRuleListener, the delayed
# and inactivity waits of AutomationRulePendingExecution), and the rule's only action starts the
# flow. Any other trigger type, or a deleted flow, has no rule.
class Flows::TriggerRuleSync
  def initialize(flow)
    @flow = flow
  end

  def perform
    trigger = @flow.published_version&.trigger || {}
    return remove if @flow.deleted? || trigger['type'] != 'event'

    rule = @flow.trigger_rule || @flow.build_trigger_rule(account: @flow.account)
    rule.assign_attributes(attributes(trigger['event'] || {}))
    rule.save!
    rule
  end

  # Errors the rule would have, for the publish validation.
  def self.errors_for(flow, trigger)
    rule = AutomationRule.new(account: flow.account, flow: flow, **new(flow).send(:attributes, trigger['event'] || {}))
    rule.valid?
    rule.errors.full_messages
  end

  private

  def attributes(event)
    {
      name: I18n.t('flows.system_name', name: @flow.name).truncate(255), description: nil,
      event_name: event['event_name'], conditions: Array(event['conditions']),
      execution_delay: event['execution_delay'].presence&.to_i, execution_delay_trigger: event['execution_delay_trigger'].presence,
      actions: [{ 'action_name' => 'start_flow', 'action_params' => [@flow.id] }], active: @flow.live?
    }
  end

  def remove
    @flow.trigger_rule&.destroy!
    nil
  end
end
