# Executar fluxo: runs another published flow for the same contact and conversation, waits
# for it to end and goes on by "Concluído" (it completed) or "Erro" (it failed, was stopped or
# could not start). A conversation this run holds is handed to the called flow and back
# (Flows::FinishService), so the AI never comes on in between. Calls nest up to MAX_DEPTH.
class Flows::Nodes::SubflowNode < Flows::Nodes::BaseNode
  MAX_DEPTH = 3

  def enter
    called = flow.account.flows.kept.find_by(id: data['flow_id'])
    return failed('not_found') if called.nil? || called.id == flow.id
    return failed('too_deep') if execution.context['depth'].to_i >= MAX_DEPTH

    result = runner.start_subflow!(called)
    return failed(result.reason) unless result.started?

    log('subflow_started', flow_name: called.name)
    Flows::Result.wait(:subflow)
  end

  def on_subflow_done(status, flow_name)
    log('subflow_finished', flow_name: flow_name, status: status)
    continue(status == 'completed' ? 'done' : 'failed')
  end

  private

  def failed(reason)
    log('subflow_failed', reason: reason.to_s)
    continue('failed')
  end
end
