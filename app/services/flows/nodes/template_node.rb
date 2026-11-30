# Template WhatsApp: sends an approved template on the WhatsApp API oficial; on
# any other inbox (QR code) sends the template's text with the variables filled
# and the quick replies as numbered options. Each quick reply is an output; a
# reply that is not one of them follows "Outra resposta" (`invalid`). Without
# buttons it only sends and goes on ("Em seguida"), like a Mensagem.
class Flows::Nodes::TemplateNode < Flows::Nodes::BaseNode
  def enter
    runner.take_over!(node) if buttons.any?
    cloud? ? send_template : send_text_version
    buttons.any? ? wait_for_reply : continue('out')
  end

  def on_reply(message)
    button = Flows::OptionMatcher.new(buttons).match(message.content) if message.content.present?
    return continue('invalid') if button.nil?

    execution.log!('option_matched', node: node, node_name: node_name, option_title: button['title'])
    save_answer(button['id'])
    continue("opt_#{button['id']}")
  end

  private

  def buttons
    Array(data['buttons'])
  end

  def params
    (data['params'] || {}).transform_values { |value| render(value) }
  end

  def cloud?
    channel = conversation.inbox.channel
    channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud'
  end

  def send_template
    template_params = { name: data['template_name'], language: data['language'], category: data['category'],
                        processed_params: { body: params } }.compact
    runner.send_message(node, content: filled_body, template_params: template_params)
  end

  def send_text_version
    lines = buttons.each_with_index.map { |button, index| "#{index + 1} - #{button['title']}" }
    send_text([filled_body, lines.join("\n")].compact_blank.join("\n\n"))
  end

  def filled_body
    params.reduce(data['body_text'].to_s) { |text, (key, value)| text.gsub("{{#{key}}}", value.to_s) }
  end
end
