# The "Tempo de primeira resposta" card of the Início page, lead by lead: for
# each conversation that arrived in the period, from the patient's first
# message to the first answer after it (V2::Reports::ReplySql), from the AI,
# the team or the WhatsApp app. The clock starts on the patient, so a lead
# opened by a campaign only counts from the moment the patient wrote back.
# Leads still waiting are left out: the Aguardando resposta card has them.
class V2::Reports::Home::FirstResponses
  FIRST_INCOMING_SQL = <<~SQL.squish.freeze
    INNER JOIN LATERAL (
      SELECT messages.created_at AS started_at
      FROM messages
      WHERE messages.conversation_id = conversations.id AND messages.account_id = conversations.account_id
        AND messages.message_type = 0
        AND COALESCE(#{V2::Reports::ReplySql::MESSAGE_ATTRS} ->> 'is_reaction', 'false') <> 'true'
      ORDER BY messages.created_at
      LIMIT 1
    ) first_incoming ON true
  SQL

  FIRST_REPLY_SQL = <<~SQL.squish.freeze
    INNER JOIN LATERAL (
      SELECT messages.created_at AS replied_at, messages.sender_id AS replier_id,
             CASE WHEN users.id IS NULL THEN 'phone'
                  WHEN #{V2::Reports::ReplySql::AI_SENDER} THEN 'ai'
                  ELSE 'team' END AS responder
      FROM messages
      LEFT JOIN users ON messages.sender_type = 'User' AND users.id = messages.sender_id
      WHERE messages.conversation_id = conversations.id AND messages.account_id = conversations.account_id
        AND #{V2::Reports::ReplySql::REPLY}
        AND messages.created_at > first_incoming.started_at
        AND (users.id IS NOT NULL OR #{V2::Reports::ReplySql::PHONE_SENDER})
      ORDER BY messages.created_at
      LIMIT 1
    ) first_reply ON true
  SQL

  DURATION = 'EXTRACT(EPOCH FROM first_reply.replied_at - first_incoming.started_at)'.freeze
  P90 = "percentile_cont(0.9) WITHIN GROUP (ORDER BY #{DURATION})".freeze

  def initialize(scope:, period:)
    @scope = scope
    @period = period
  end

  # P90 in seconds: 90% of the leads were answered within it.
  def summary
    current = ActiveRecord::Base.sanitize_sql(['conversations.created_at >= ?', period.range.first])
    stats = answered(period.previous.first...period.range.last).select(<<~SQL.squish).take
      #{P90} FILTER (WHERE #{current}) AS p90,
      #{P90} FILTER (WHERE NOT #{current}) AS previous,
      #{P90} FILTER (WHERE #{current} AND first_reply.responder = 'ai') AS ai_p90,
      #{P90} FILTER (WHERE #{current} AND first_reply.responder <> 'ai') AS team_p90,
      COUNT(*) FILTER (WHERE #{current}) AS answered
    SQL
    { p90: stats.p90&.round, previous: stats.previous&.round, ai_p90: stats.ai_p90&.round,
      team_p90: stats.team_p90&.round, answered: stats.answered }
  end

  # The longest waits of the period, longest first, as
  # `[conversation_id, started_at, seconds, responder, replier_id]`.
  def slowest(limit: 10)
    answered(period.range).order(Arel.sql("#{DURATION} DESC")).limit(limit)
                          .pluck(:id, Arel.sql('first_incoming.started_at'), Arel.sql(DURATION),
                                 Arel.sql('first_reply.responder'), Arel.sql('first_reply.replier_id'))
                          .map { |id, started_at, duration, responder, replier_id| [id, started_at, duration.to_i, responder, replier_id] }
  end

  private

  attr_reader :scope, :period

  def answered(range)
    scope.conversations.unscope(:order).where(created_at: range).joins(FIRST_INCOMING_SQL)
         .joins(ActiveRecord::Base.sanitize_sql([FIRST_REPLY_SQL, { ai_user_id: Conversation.ai_user_id || 0 }]))
  end
end
