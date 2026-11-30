# Mensagem: 1 to 5 balloons sent in order, each with an optional pause before
# it (0..60 s, "digitando…" where the channel allows). A pause parks the
# execution and the runner comes back to the next balloon (on_resume). With an
# inbox chosen ("Enviar pela caixa"), the run moves to the contact's
# conversation in that inbox first (Flows::Runner#use_inbox!).
class Flows::Nodes::MessageNode < Flows::Nodes::BaseNode
  MAX_DELAY = 60

  def enter
    runner.use_inbox!(data['inbox_id']) if data['inbox_id'].present?
    deliver_from(0, paused: false)
  end

  def on_resume
    cursor = execution.context['balloon'] || {}
    return deliver_from(0, paused: false) unless cursor['node_id'] == node['id']

    deliver_from(cursor['index'].to_i, paused: true)
  end

  private

  def deliver_from(index, paused:)
    balloons = Array(data['messages']).first(5)
    while index < balloons.size
      balloon = balloons[index]
      delay = balloon['delay_seconds'].to_i.clamp(0, MAX_DELAY)
      if delay.positive? && !paused
        execution.context['balloon'] = { 'node_id' => node['id'], 'index' => index }
        runner.typing_on
        return Flows::Result.delay(delay)
      end

      deliver(balloon)
      paused = false
      index += 1
    end
    execution.context.delete('balloon')
    continue('out')
  end

  def deliver(balloon)
    if balloon['kind'] == 'attachment' && balloon['blob_id'].present?
      blob = flow.files.blobs.find_by(id: balloon['blob_id'])
      return runner.send_message(node, content: render(balloon['content']).presence, attachments: [blob]) if blob
    end
    send_text(balloon['content']) if balloon['content'].present?
  end
end
