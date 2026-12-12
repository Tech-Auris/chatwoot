# Relatórios → IA → Humano: every handover the IA made to a team and what
# happened next. The filters on top (period, inbox, reason, team, agent) feed
# the cards; the clicked card (`status_tag`) and the first reply filter narrow
# only the list, the distribution and the CSVs, so the cards keep showing the
# whole picture.
class Api::V2::Accounts::IaHumanDistributionReportsController < Api::V1::Accounts::BaseController
  PER_PAGE = 50
  CSV_LIMIT = 10_000

  # Same rule as AiAssignmentAttempt#status_tag, in SQL, shared by the cards
  # and the card filter.
  STATUS_TAG_SQL = {
    'assigned_via_team' => 'agent_assigned_id IS NOT NULL AND agent_assigned_id = ANY(online_user_ids)',
    'assigned_via_team_offline' => 'agent_assigned_id IS NOT NULL AND NOT (agent_assigned_id = ANY(online_user_ids))',
    'failed_with_online' => 'agent_assigned_id IS NULL AND cardinality(online_user_ids) > 0 ' \
                            'AND (eligible_user_ids IS NULL OR cardinality(eligible_user_ids) > 0)',
    'failed_not_eligible' => 'agent_assigned_id IS NULL AND cardinality(online_user_ids) > 0 AND cardinality(eligible_user_ids) = 0',
    'failed_no_online' => 'agent_assigned_id IS NULL AND cardinality(online_user_ids) = 0'
  }.freeze

  STATUS_COUNTS_SQL = [
    'COUNT(*) AS total',
    *STATUS_TAG_SQL.map { |tag, condition| "COUNT(*) FILTER (WHERE #{condition}) AS #{tag}" },
    "AVG(#{Reports::IaHuman::Distribution::REPLY_SECONDS_SQL})::integer AS avg_first_reply_seconds",
    'COUNT(*) FILTER (WHERE first_reply.replied_at IS NULL) AS without_human_reply'
  ].join(', ').freeze

  # First message a human sent the patient after this handover and before the
  # next one, by the rule of V2::Reports::ReplySql: not from the AI, and a
  # reply sent from the WhatsApp app itself counts as human too.
  FIRST_REPLY_JOIN_SQL = <<~SQL.squish.freeze
    LEFT JOIN LATERAL (
      SELECT messages.created_at AS replied_at, messages.sender_id AS replier_id
      FROM messages
      LEFT JOIN users ON messages.sender_type = 'User' AND users.id = messages.sender_id
      WHERE messages.conversation_id = ai_assignment_attempts.conversation_id
        AND #{V2::Reports::ReplySql::REPLY}
        AND messages.created_at > ai_assignment_attempts.created_at
        AND messages.created_at < COALESCE((
          SELECT MIN(next_attempt.created_at) FROM ai_assignment_attempts next_attempt
          WHERE next_attempt.conversation_id = ai_assignment_attempts.conversation_id
            AND next_attempt.created_at > ai_assignment_attempts.created_at
        ), 'infinity')
        AND #{V2::Reports::ReplySql::HUMAN_SENDER}
      ORDER BY messages.created_at
      LIMIT 1
    ) first_reply ON true
  SQL

  # Sortable columns → SQL; anything else falls back to the default order.
  # First reply: unanswered vs answered first, then the time waited (so far).
  SORTS = {
    'transfer' => ['ai_assignment_attempts.created_at'],
    'lead_created' => ['conversations.created_at', 'ai_assignment_attempts.created_at'],
    'conversation' => ['conversations.display_id'],
    'inbox' => ['sort_inboxes.name'],
    'team' => ['sort_teams.name'],
    'agent' => ['sort_agents.name'],
    'first_reply' => ['(first_reply.replied_at IS NULL)', 'COALESCE(first_reply.replied_at, NOW()) - ai_assignment_attempts.created_at'],
    'status' => ["CASE #{STATUS_TAG_SQL.values.each_with_index.map { |condition, i| "WHEN #{condition} THEN #{i}" }.join(' ')} END"]
  }.freeze
  SORT_JOINS = {
    'lead_created' => :conversation,
    'conversation' => :conversation,
    'inbox' => [:conversation, 'INNER JOIN inboxes sort_inboxes ON sort_inboxes.id = conversations.inbox_id'],
    'team' => 'LEFT JOIN teams sort_teams ON sort_teams.id = ai_assignment_attempts.team_id',
    'agent' => 'LEFT JOIN users sort_agents ON sort_agents.id = ai_assignment_attempts.agent_assigned_id'
  }.freeze

  before_action :check_authorization

  def index
    base = filtered_scope
    listed = narrowed(base)
    respond_to do |format|
      format.json do
        render json: { rows: Reports::IaHuman::Rows.new(with_first_reply(listed).page(current_page).per(PER_PAGE)),
                       totals: totals(base),
                       meta: { current_page: current_page, per_page: PER_PAGE, total_count: listed.count } }
      end
      format.csv { send_data Reports::IaHuman::Rows.new(with_first_reply(listed).limit(CSV_LIMIT)).to_csv, filename: 'ia-humano.csv' }
    end
  end

  def distribution
    distribution = Reports::IaHuman::Distribution.new(narrowed(filtered_scope))
    respond_to do |format|
      format.json { render json: distribution }
      format.csv { send_data distribution.to_csv, filename: 'ia-humano-distribuicao.csv' }
    end
  end

  private

  def check_authorization
    authorize :report, :view?
  end

  # Whatever period the filter asks for: the attempts are kept for good.
  def report_range
    (parse_unix_timestamp(params[:from]) || Time.current.beginning_of_day)..(parse_unix_timestamp(params[:to]) || Time.current)
  end

  def parse_unix_timestamp(raw)
    return nil if raw.blank?

    Time.zone.at(raw.to_i)
  end

  def current_page
    [params[:page].to_i, 1].max
  end

  def inbox_id
    params[:inbox_id].presence&.to_i
  end

  def lead_created_basis?
    params[:date_basis] == 'lead_created'
  end

  # `date_basis` picks what the date range filters on: when the IA handed the
  # conversation over (default), or when the lead's conversation was created —
  # the latter lists every handover of the leads that came in that period.
  def dated_scope
    scope = AiAssignmentAttempt.for_account(Current.account.id)
    scope = if lead_created_basis?
              scope.joins(:conversation).where(conversations: { created_at: report_range })
            else
              scope.where(created_at: report_range)
            end
    scope.joins(ActiveRecord::Base.sanitize_sql([FIRST_REPLY_JOIN_SQL, { ai_user_id: Conversation.ai_user_id || 0 }]))
  end

  def filtered_scope
    scope = dated_scope
    scope = scope.for_inbox(inbox_id) if inbox_id
    scope = scope.where(reason: params[:reason]) if AiAssignmentAttempt.reasons.key?(params[:reason])
    scope = scope.where(team_id: params[:team_id].to_i) if params[:team_id].present?
    filter_agent(scope)
  end

  # `none`: the handovers nobody was assigned to.
  def filter_agent(scope)
    return scope if params[:agent_id].blank?

    scope.where(agent_assigned_id: params[:agent_id] == 'none' ? nil : params[:agent_id].to_i)
  end

  # The clicked card and the first reply filter: list, distribution and CSV only.
  def narrowed(scope)
    scope = scope.where(STATUS_TAG_SQL[params[:status_tag]]) if STATUS_TAG_SQL.key?(params[:status_tag])
    case params[:first_reply]
    when 'replied' then scope.where.not(first_reply: { replied_at: nil })
    when 'unanswered' then scope.where(first_reply: { replied_at: nil })
    else scope
    end
  end

  # Newest first by default, on the same date the period is filtered by.
  def sorted(scope)
    key = params[:sort] if SORTS.key?(params[:sort])
    key ||= lead_created_basis? ? 'lead_created' : 'transfer'
    direction = params[:direction] == 'asc' ? 'ASC' : 'DESC'
    scope = scope.joins(SORT_JOINS[key]) if SORT_JOINS.key?(key)
    scope.order(Arel.sql([*SORTS[key], 'ai_assignment_attempts.id'].map { |sql| "#{sql} #{direction}" }.join(', ')))
  end

  def with_first_reply(scope)
    sorted(scope).select('ai_assignment_attempts.*, first_reply.replied_at, first_reply.replier_id')
                 .includes(:team, :agent_assigned, conversation: :inbox)
  end

  def totals(scope)
    totals = scope.select(STATUS_COUNTS_SQL).take.attributes.except('id').symbolize_keys
    totals[:leads_created] = leads_created_count if lead_created_basis?
    totals
  end

  # Every lead (conversation) that came in during the range, handed over or not,
  # so the handovers can be read against how many leads there were.
  def leads_created_count
    scope = Current.account.conversations.where(created_at: report_range)
    scope = scope.where(inbox_id: inbox_id) if inbox_id
    scope.count
  end
end
