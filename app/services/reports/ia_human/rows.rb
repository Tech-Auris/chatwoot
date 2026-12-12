# Rows of the IA → Humano list, for the screen and for the CSV. Expects the
# attempts selected with `first_reply.replied_at` and `first_reply.replier_id`.
class Reports::IaHuman::Rows
  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  STATUS_TEXTS = {
    'assigned_via_team' => 'atribuído via time',
    'assigned_via_team_offline' => 'atribuído via time (agente offline)',
    'failed_not_eligible' => 'não conseguiu atribuir - ninguém apto na caixa',
    'failed_no_online' => 'não conseguiu atribuir - ninguém ativo',
    'failed_with_online' => 'não conseguiu atribuir'
  }.freeze
  REASON_TEXTS = { 'ai' => 'IA', 'schedule' => 'Horário da IA desligada' }.freeze
  CSV_HEADER = ['Data/hora transferência', 'Lead criado', 'Conversa', 'Caixa', 'Time', 'Agente', 'Ativos no time',
                '1ª resposta humana (min)', 'Respondido por', 'Status', 'Motivo'].freeze

  def initialize(attempts)
    @attempts = attempts.to_a
    # One query for every name the rows show (team members on at the time and
    # who replied first), not one per row.
    user_ids = @attempts.flat_map(&:online_user_ids) + @attempts.filter_map(&:replier_id)
    @names = User.where(id: user_ids.uniq).pluck(:id, :name).to_h
  end

  def as_json(*)
    @attempts.map { |attempt| build_row(attempt) }
  end

  def to_csv
    SafeCsv.generate do |csv|
      csv << CSV_HEADER
      as_json.each { |row| csv << csv_row(row) }
    end
  end

  private

  def build_row(attempt)
    status_tag = attempt.status_tag
    {
      **transfer_time_fields(attempt),
      **conversation_fields(attempt.conversation),
      team_id: attempt.team_id,
      team_name: attempt.team&.name,
      agent_id: attempt.agent_assigned_id,
      agent_name: attempt.agent_assigned&.name,
      online_team_members: attempt.online_user_ids.filter_map { |id| { id: id, name: @names[id] } if @names.key?(id) },
      status_tag: status_tag,
      status_text: STATUS_TEXTS[status_tag],
      reason: attempt.reason,
      **first_reply_fields(attempt)
    }
  end

  def transfer_time_fields(attempt)
    in_brt = attempt.created_at.in_time_zone(TZ)
    { timestamp: in_brt.iso8601, date_label: in_brt.strftime('%d/%m/%Y'), time_label: in_brt.strftime('%H:%M:%S') }
  end

  def conversation_fields(conversation)
    {
      lead_created_label: conversation.created_at.in_time_zone(TZ).strftime('%d/%m/%Y %H:%M:%S'),
      conversation_id: conversation.display_id,
      inbox_id: conversation.inbox_id,
      inbox_name: conversation.inbox&.name
    }
  end

  # Wall-clock time from the handover to the first human reply; nil while
  # nobody has answered (the screen then shows how long it has been waiting).
  def first_reply_fields(attempt)
    return { first_reply_seconds: nil, first_reply_by: nil } if attempt.replied_at.nil?

    { first_reply_seconds: (attempt.replied_at - attempt.created_at).to_i, first_reply_by: @names[attempt.replier_id] }
  end

  def csv_row(row)
    [
      "#{row[:date_label]} #{row[:time_label]}", row[:lead_created_label], row[:conversation_id], row[:inbox_name],
      row[:team_name], row[:agent_name], row[:online_team_members].pluck(:name).join(', '),
      row[:first_reply_seconds] && (row[:first_reply_seconds] / 60.0).round, row[:first_reply_by],
      row[:status_text], REASON_TEXTS[row[:reason]]
    ]
  end
end
