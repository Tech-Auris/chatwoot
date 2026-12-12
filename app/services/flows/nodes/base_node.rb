# A block type of the flow. The runner calls `enter` when the execution
# reaches the block and, for blocks that wait, `on_reply`, `on_timeout`,
# `on_resume` or `on_secretary_transferred` when that input arrives. Every
# callback returns a Flows::Result.
class Flows::Nodes::BaseNode
  attr_reader :runner, :node

  delegate :execution, :conversation, :version, :flow, :settings, to: :runner

  def initialize(runner, node)
    @runner = runner
    @node = node
  end

  def enter
    raise NotImplementedError
  end

  def on_reply(_message)
    continue('out')
  end

  def on_timeout
    continue('no_reply')
  end

  def on_resume
    enter
  end

  def on_secretary_transferred(_by)
    continue('out')
  end

  private

  def data
    node['data'] || {}
  end

  def node_name
    data['name'].presence
  end

  def continue(handle) = Flows::Result.continue(handle)
  def finish(reason) = Flows::Result.finish(reason)

  def connected?(handle)
    version.connected?(node['id'], handle)
  end

  def log(kind, **payload)
    execution.log!(kind, node: node, node_name: node_name, **payload)
  end

  def render(text, assigns = {})
    Flows::Text.render(text, execution, assigns)
  end

  def send_text(content, **)
    runner.send_message(node, content: render(content), **)
  end

  def send_note(content)
    return if content.blank?

    runner.send_message(node, content: render(content), private: true)
  end

  # Waits for the patient's reply; the "Sem resposta" deadline is the block's own when its
  # output is connected, else the flow default (Configurações).
  def wait_for_reply
    own = data['no_reply_minutes'].to_i if connected?('no_reply')
    runner.wait_for_reply(node, own.to_i.positive? ? own : nil)
  end

  def attempts
    execution.context.dig('attempts', node['id']).to_i
  end

  def count_attempt!
    (execution.context['attempts'] ||= {})[node['id']] = attempts + 1
  end

  def max_attempts
    [settings['max_attempts'].to_i, 1].max
  end

  def save_answer(value)
    execution.answers[node['id']] = value
  end

  # Writes a captured value on the contact or the conversation (name, e-mail or a custom attribute).
  def store_value(target, value) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity
    return if target.blank? || value.nil?

    case target['type']
    when 'contact_name' then conversation.contact.update!(name: value)
    when 'contact_email' then conversation.contact.update!(email: value)
    when 'contact_attribute', 'contact'
      contact = conversation.contact
      contact.update!(custom_attributes: (contact.custom_attributes || {}).merge(target['key'] => value))
    when 'conversation_attribute', 'conversation'
      conversation.update!(custom_attributes: (conversation.custom_attributes || {}).merge(target['key'] => value))
    end
    execution.log!('attribute_saved', node: node, key: target['key'] || target['type'], value: value.to_s.truncate(200))
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity
end
