# IA → Humano handovers per assigned agent (plus "Sem agente") and per hour of
# the day in Brasília time, summing the whole period. Expects the attempts
# scope joined with the `first_reply` lateral.
class Reports::IaHuman::Distribution
  HOUR_SQL = "EXTRACT(HOUR FROM ai_assignment_attempts.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'America/Sao_Paulo')::integer".freeze
  REPLY_SECONDS_SQL = 'EXTRACT(EPOCH FROM first_reply.replied_at - ai_assignment_attempts.created_at)'.freeze
  NO_AGENT_LABEL = 'Sem agente'.freeze

  def initialize(scope)
    # [agent_id, hour, received, unanswered, reply seconds summed, replied]
    @groups = scope.group(:agent_assigned_id, Arel.sql(HOUR_SQL)).pluck(
      :agent_assigned_id, Arel.sql(HOUR_SQL), Arel.sql('COUNT(*)'),
      Arel.sql('COUNT(*) FILTER (WHERE first_reply.replied_at IS NULL)'),
      Arel.sql("COALESCE(SUM(#{REPLY_SECONDS_SQL}), 0)"), Arel.sql('COUNT(first_reply.replied_at)')
    )
  end

  def as_json(*)
    { rows: rows, total: summarize(nil, nil, @groups), hours: hours }
  end

  def to_csv
    data = as_json
    total = data[:total][:received]
    SafeCsv.generate do |csv|
      csv << ['Atendente', 'Recebidos', 'Do total (%)', 'Sem resposta humana', 'Tempo médio 1ª resposta (min)', *hours.map { |h| "#{h}h" }]
      data[:rows].each { |row| csv << csv_row(row, row[:agent_id] ? row[:agent_name] : NO_AGENT_LABEL, total) }
      csv << csv_row(data[:total], 'Total', total)
    end
  end

  private

  # Agents by most received, then "Sem agente" so the lines add up to the total.
  def rows
    names = User.where(id: @groups.filter_map(&:first).uniq).pluck(:id, :name).to_h
    all = @groups.group_by(&:first).map { |agent_id, groups| summarize(agent_id, names[agent_id], groups) }
    agents, no_agent = all.partition { |row| row[:agent_id] }
    agents.sort_by { |row| [-row[:received], row[:agent_name].to_s] } + no_agent
  end

  # Only the span of hours that had a handover, not 24 empty columns.
  def hours
    min, max = @groups.map(&:second).minmax
    min ? (min..max).to_a : []
  end

  def summarize(agent_id, agent_name, groups)
    replied = groups.sum { |group| group[5] }
    {
      agent_id: agent_id,
      agent_name: agent_name,
      received: groups.sum(&:third),
      without_human_reply: groups.sum(&:fourth),
      avg_first_reply_seconds: replied.zero? ? nil : (groups.sum { |group| group[4] } / replied).round,
      hours: groups.each_with_object(Hash.new(0)) { |group, by_hour| by_hour[group.second] += group.third }
    }
  end

  def csv_row(row, label, total)
    [label, row[:received], total.zero? ? 0 : (row[:received] * 100.0 / total).round, row[:without_human_reply],
     row[:avg_first_reply_seconds] && (row[:avg_first_reply_seconds] / 60.0).round, *hours.map { |h| row[:hours][h] }]
  end
end
