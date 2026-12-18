# What an import did (or would do, in a dry-run): counts per kind of record, which fields change in
# the records already imported (the "Comparar com o Dashboard"), the values that did not
# fit the Rails cadastro and were dropped, and what someone must review by hand (free-text
# exceptions, price lines without a professional…).
class DashboardMigration::Report
  attr_reader :counts, :changes, :review, :errors

  def initialize
    @counts = Hash.new { |hash, key| hash[key] = Hash.new(0) }
    @changes = []
    @review = []
    @errors = []
  end

  def count(kind, result)
    counts[kind][result] += 1
  end

  def change!(message)
    changes << message
  end

  def review!(message)
    review << message
  end

  def error!(message)
    errors << message
  end

  def to_h
    { counts: counts.transform_values(&:to_h), changes: changes, review: review, errors: errors }
  end

  def to_s
    lines = counts.map { |kind, result| "#{kind}: #{result.map { |name, total| "#{total} #{name}" }.join(', ')}" }
    lines += changes.map { |message| "Muda: #{message}" }
    lines += review.map { |message| "Revisar: #{message}" }
    lines += errors.map { |message| "Erro: #{message}" }
    lines.join("\n")
  end
end
