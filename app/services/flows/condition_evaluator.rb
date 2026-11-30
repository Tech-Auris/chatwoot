# Evaluates the rules of a Condição block branch on one loaded conversation, in
# Ruby (the Automations evaluate in SQL). Rules of a branch are joined by AND.
# Operator names are the Automations' ones so the editor reuses their inputs.
class Flows::ConditionEvaluator
  CONTACT_RULE_TYPES = %w[contact contact_attribute answer].freeze

  def initialize(execution)
    @execution = execution
    @conversation = execution.conversation
    @contact = execution.contact || @conversation&.contact
  end

  # A run without a conversation (pipeline, scheduled, webhook) only matches rules about the contact.
  def match?(rules)
    return Array(rules).all? { |rule| CONTACT_RULE_TYPES.include?(rule['attribute_type']) && rule_matches?(rule) } if @conversation.nil?

    Array(rules).all? { |rule| rule_matches?(rule) }
  end

  private

  def rule_matches?(rule) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    values = Array(rule['values']).map { |value| value.is_a?(Hash) ? (value['id'] || value['value']) : value }
    case rule['attribute_type']
    when 'label' then set_rule(rule['operator'], label_titles, values.map(&:to_s))
    when 'inbox' then set_rule(rule['operator'], [@conversation.inbox_id.to_s], values.map(&:to_s))
    when 'funnel_stage' then set_rule(rule['operator'], [@conversation.funnel_stage_id.to_s], values.map(&:to_s))
    when 'pipeline_stage' then set_rule(rule['operator'], pipeline_stage_ids, values.map(&:to_s))
    when 'history' then values.map(&:to_s).include?(new_contact? ? 'new' : 'returning')
    else compare(rule['operator'], read(rule), values.first)
    end
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def read(rule) # rubocop:disable Metrics/CyclomaticComplexity
    key = rule['attribute_key'].to_s
    case rule['attribute_type']
    when 'contact_attribute' then @contact.custom_attributes&.dig(key)
    when 'conversation_attribute' then @conversation.custom_attributes&.dig(key)
    when 'contact' then @contact.try(key) if %w[name email phone_number].include?(key)
    when 'answer' then @execution.answers[key]
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def set_rule(operator, actual, expected)
    hit = actual.intersect?(expected)
    operator == 'not_equal_to' ? !hit : hit
  end

  def compare(operator, actual, expected) # rubocop:disable Metrics/CyclomaticComplexity
    case operator
    when 'is_present' then actual.present?
    when 'is_not_present' then actual.blank?
    when 'equal_to' then normalized(actual) == normalized(expected)
    when 'not_equal_to' then normalized(actual) != normalized(expected)
    when 'contains' then normalized(actual).include?(normalized(expected))
    when 'does_not_contain' then normalized(actual).exclude?(normalized(expected))
    when 'starts_with' then normalized(actual).start_with?(normalized(expected))
    when 'is_greater_than' then ordered(actual, expected) { |a, b| a > b }
    when 'is_less_than' then ordered(actual, expected) { |a, b| a < b }
    else false
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def normalized(value)
    Flows::Text.normalize(value.to_s)
  end

  def ordered(actual, expected)
    a = comparable(actual)
    b = comparable(expected)
    return false if a.nil? || b.nil? || a.class != b.class

    yield a, b
  end

  def comparable(value)
    return value if value.is_a?(Numeric)

    text = value.to_s.strip
    return Float(text.tr(',', '.')) if text.match?(/\A-?\d+([.,]\d+)?\z/)

    Date.parse(text)
  rescue ArgumentError
    nil
  end

  def new_contact?
    Flows::Audience.new(@conversation, before_message_id: @execution.context['trigger_message_id']).new_contact?
  end

  def label_titles
    (@conversation.label_list + @contact.label_list).map(&:to_s)
  end

  def pipeline_stage_ids
    @contact.pipeline_entries.open_entries.pluck(:pipeline_stage_id).map(&:to_s)
  end
end
