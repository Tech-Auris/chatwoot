# Público: loads the chosen Públicos into the run (a run without contact, Flows::RunMode), for
# the Webhook to send in batches. "Público vazio" when nobody is left, if that output is used.
class Flows::Nodes::AudienceNode < Flows::Nodes::BaseNode
  def enter
    entries = Flows::AudienceList.new(flow.account, data).entries
    execution.context['audience'] = { 'entries' => entries, 'total' => entries.size }
    log('audience_loaded', total: entries.size)
    entries.empty? && connected?('empty') ? continue('empty') : continue('out')
  end
end
