# Validates and normalizes the answer to a Pergunta block. Returns the value to
# store, or nil when the answer is not acceptable for the block's validation.
class Flows::AnswerValidator
  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  YES = %w[sim s yes y].freeze
  NO = %w[nao n no].freeze

  def initialize(validation:, min_length: 2, list_values: [])
    @validation = validation.presence || 'text'
    @min_length = (min_length.presence || 2).to_i
    @list_values = Array(list_values)
  end

  def call(text)
    text = text.to_s.strip
    return if text.blank?

    send("validate_#{@validation}", text)
  rescue NoMethodError
    validate_text(text)
  end

  private

  def validate_text(text)
    text if text.length >= @min_length
  end

  def validate_full_name(text)
    text.squish if text.split(/\s+/).count { |word| word.length >= 2 } >= 2
  end

  def validate_number(text)
    cleaned = text.gsub(/[^\d,.-]/, '')
    cleaned = cleaned.delete('.').tr(',', '.') if cleaned.include?(',')
    Float(cleaned).then { |value| (value % 1).zero? ? value.to_i : value }
  rescue ArgumentError, TypeError
    nil
  end

  def validate_email(text)
    text.downcase if text.match?(EMAIL)
  end

  def validate_phone(text)
    digits = text.gsub(/\D/, '').delete_prefix('55')
    "+55#{digits}" if digits.length.between?(10, 11)
  end

  def validate_date(text)
    day, month, year = text.split(%r{[/.-]}).map(&:to_i)
    year = Date.current.year if year.nil? || year.zero?
    year += 2000 if year < 100
    Date.new(year, month, day).strftime('%Y-%m-%d')
  rescue ArgumentError, TypeError
    nil
  end

  def validate_cpf(text)
    digits = text.gsub(/\D/, '')
    return unless digits.length == 11 && digits.chars.uniq.size > 1

    numbers = digits.chars.map(&:to_i)
    return unless cpf_digit(numbers.first(9)) == numbers[9] && cpf_digit(numbers.first(10)) == numbers[10]

    digits
  end

  def cpf_digit(numbers)
    sum = numbers.each_with_index.sum { |number, index| number * (numbers.size + 1 - index) }
    rest = (sum * 10) % 11
    rest == 10 ? 0 : rest
  end

  def validate_list(text)
    options = @list_values.map { |value| { 'title' => value } }
    Flows::OptionMatcher.new(options).match(text)&.dig('title')
  end

  def validate_boolean(text)
    normalized = Flows::Text.normalize(text)
    return true if YES.include?(normalized)

    false if NO.include?(normalized)
  end
end
