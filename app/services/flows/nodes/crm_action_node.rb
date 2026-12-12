# Ação no CRM: runs its actions in order without messaging the patient. A
# failing action is logged and the flow goes on (like the Automations).
class Flows::Nodes::CrmActionNode < Flows::Nodes::BaseNode
  def enter
    return log_without_conversation if runner.ensure_conversation!(open: false).nil?

    Flows::CrmActionService.new(execution, node).perform
    continue('out')
  end

  private

  # A contact-level run (pipeline, webhook, scheduled) of a contact who never talked to the clinic.
  def log_without_conversation
    log('crm_action_failed', action_name: 'all', error: 'no conversation')
    continue('out')
  end
end
