# Condição: the first branch whose rules all match wins; none → "Senão".
class Flows::Nodes::ConditionNode < Flows::Nodes::BaseNode
  # [handle, branch name]; also read by Flows::StartService to walk to the Secretária.
  def self.choose(execution, data)
    evaluator = Flows::ConditionEvaluator.new(execution)
    branch = Array(data['branches']).first(5).find { |candidate| evaluator.match?(candidate['rules']) }
    branch ? ["branch_#{branch['id']}", branch['name']] : ['else', nil]
  end

  def enter
    handle, name = self.class.choose(execution, data)
    log('branch_taken', branch_name: name.presence || I18n.t('flows.branch.else'))
    continue(handle)
  end
end
