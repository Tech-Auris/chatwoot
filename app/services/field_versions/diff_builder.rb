# What changed from a FieldVersion to the current value, word by word, as
# escaped HTML: removed text in <del>, added text in <ins> (styled by the
# page). A text gives one segment; an object (follow-up, AI setup) gives one
# segment per changed key.
class FieldVersions::DiffBuilder
  Segment = Struct.new(:label, :html)

  def initialize(from, to)
    @from = from
    @to = to
  end

  def segments
    return [Segment.new(nil, word_diff(text(@from), text(@to)))] unless @from.is_a?(Hash) || @to.is_a?(Hash)

    from = @from || {}
    to = @to || {}
    (to.keys | from.keys).reject { |key| from[key] == to[key] }.map do |key|
      Segment.new(key, word_diff(text(from[key]), text(to[key])))
    end
  end

  private

  def text(value)
    case value
    when nil then ''
    when Array then value.join("\n")
    when Hash then JSON.pretty_generate(value)
    else value.to_s
    end
  end

  def word_diff(from, to)
    chunks = Diff::LCS.sdiff(tokens(from), tokens(to)).chunk_while { |a, b| unchanged?(a) == unchanged?(b) }
    chunks.map { |chunk| chunk_html(chunk) }.join.html_safe # rubocop:disable Rails/OutputSafety
  end

  def chunk_html(chunk)
    return escape(chunk.map(&:old_element).join) if unchanged?(chunk.first)

    removed = chunk.reject { |change| change.action == '+' }.map(&:old_element).join
    added = chunk.reject { |change| change.action == '-' }.map(&:new_element).join
    wrap('del', removed) + wrap('ins', added)
  end

  def wrap(tag, text)
    text.empty? ? '' : "<#{tag}>#{escape(text)}</#{tag}>"
  end

  def unchanged?(change)
    change.action == '='
  end

  def tokens(text)
    text.scan(/\s+|\S+/)
  end

  def escape(text)
    ERB::Util.html_escape(text)
  end
end
