# Ação no CRM: runs its actions in order without messaging the patient. A
# failing action is logged and the flow goes on (like the Automations).
class Flows::Nodes::CrmActionNode < Flows::Nodes::BaseNode
  def enter
    Flows::CrmActionService.new(execution, node).perform
    continue('out')
  end
end
