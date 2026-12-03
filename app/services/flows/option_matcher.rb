# Recognizes which option of a Menu (or of a Template's quick replies) a reply
# picks: the option number ("1", "1.", "opção 1"), its title or one of its
# "aceita também" words, ignoring case, accents and surrounding spaces. A tap on
# a WhatsApp button or list row arrives as the title.
class Flows::OptionMatcher
  NUMBER_PATTERN = /\A(?:op[cç][aã]o\s*)?(\d{1,2})[.)]?\z/

  def initialize(options)
    @options = Array(options)
  end

  def match(text)
    normalized = Flows::Text.normalize(text)
    return if normalized.blank?

    by_number(normalized) || by_title(normalized) || by_alias(normalized)
  end

  private

  def by_number(normalized)
    number = normalized[NUMBER_PATTERN, 1]
    number && @options[number.to_i - 1]
  end

  def by_title(normalized)
    @options.find { |option| Flows::Text.normalize(option['title']) == normalized }
  end

  def by_alias(normalized)
    @options.find do |option|
      Array(option['aliases']).any? do |word|
        word = Flows::Text.normalize(word)
        word.present? && (normalized == word || normalized.match?(/\b#{Regexp.escape(word)}\b/))
      end
    end
  end
end
