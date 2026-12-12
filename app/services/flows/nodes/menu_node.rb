# Menu: an opening text and up to 10 options. WhatsApp API oficial and the site
# widget get native buttons/list (`input_select`); every other channel gets a
# numbered text. The reply is recognized by number, title or "aceita também".
class Flows::Nodes::MenuNode < Flows::Nodes::BaseNode
  INTERACTIVE_CHANNELS = %w[Channel::WebWidget].freeze

  def enter
    present_menu
  end

  def on_reply(message)
    option = Flows::OptionMatcher.new(options).match(message.content) if message.content.present?
    return invalid if option.nil?

    execution.log!('option_matched', node: node, node_name: node_name, option_title: option['title'])
    save_answer(option['id'])
    store_value(data['save_to'], option['title'])
    continue("opt_#{option['id']}")
  end

  private

  def options
    Array(data['options']).first(10)
  end

  def present_menu
    runner.take_over!(node)
    if interactive?
      items = options.map { |option| { title: option['title'].to_s.truncate(list? ? 24 : 20), value: "opt_#{option['id']}" } }
      runner.send_message(node, content: render(data['content']), content_type: 'input_select',
                                content_attributes: { items: items, interactive_type: list? ? 'list' : 'button',
                                                      list_button_text: data['list_button_text'].presence })
    else
      send_text(numbered_text)
    end
    wait_for_reply
  end

  def numbered_text
    lines = options.each_with_index.map { |option, index| "#{index + 1} - #{option['title']}" }
    footer = data.key?('footer') ? data['footer'] : I18n.t('flows.menu.footer')
    [data['content'].presence, lines.join("\n"), footer.presence].compact.join("\n\n")
  end

  def invalid
    count_attempt!
    log('invalid_reply', attempt: attempts)
    return continue('invalid') if attempts >= max_attempts

    send_text(settings['invalid_reply_message']) if settings['invalid_reply_message'].present?
    present_menu
  end

  def interactive?
    channel = conversation.inbox.channel
    INTERACTIVE_CHANNELS.include?(channel.class.name) || (channel.is_a?(Channel::Whatsapp) && channel.provider == 'whatsapp_cloud')
  end

  def list?
    data['interactive_type'] == 'list' || options.size > 3
  end
end
