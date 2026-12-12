# Pergunta: asks, validates the answer for the chosen type and stores it on the
# contact or the conversation. An invalid answer repeats the question with the
# flow's invalid-reply message until the attempts run out ("Resposta inválida").
class Flows::Nodes::QuestionNode < Flows::Nodes::BaseNode
  def enter
    ask
  end

  def on_reply(message)
    value = message.attachments.any? && message.content.blank? ? nil : validator.call(message.content)
    return invalid if value.nil?

    save_answer(value)
    store_value(data['target'], value)
    continue('answered')
  end

  private

  def ask
    runner.take_over!(node)
    send_text(data['content'])
    wait_for_reply
  end

  def invalid
    count_attempt!
    log('invalid_reply', attempt: attempts)
    return continue('invalid') if attempts >= max_attempts

    send_text(settings['invalid_reply_message']) if settings['invalid_reply_message'].present?
    ask
  end

  def validator
    Flows::AnswerValidator.new(validation: data['validation'], min_length: data['min_length'], list_values: list_values)
  end

  def list_values
    target = data['target'] || {}
    model = target['type'] == 'conversation_attribute' ? 'conversation_attribute' : 'contact_attribute'
    definition = conversation.account.custom_attribute_definitions.find_by(attribute_key: target['key'], attribute_model: model)
    Array(definition&.attribute_values)
  end
end
