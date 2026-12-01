# Revenue of the attendances ("Comparecimento (ganho)") in a period, per
# conversation, for the reports' revenue and ROAS: the realized value of the
# attendance's appointment, else its expected value, else the average ticket.
# An appointment counts once even when the card entered the stage twice; a
# new cycle with another appointment adds up. Empty when the account does not
# calculate revenue (AccountRevenueTracking).
class Funnel::AttendanceRevenue
  STAGE_NAME = 'Comparecimento (ganho)'.freeze

  pattr_initialize [:account!, { range: nil }]

  def by_conversation
    return {} unless account.revenue_tracking?

    scope = account.funnel_stage_changes.where(new_stage: STAGE_NAME)
    scope = scope.where(created_at: range) if range.present?
    rows = scope.left_joins(:appointment).distinct.pluck(
      :conversation_id, :appointment_id, Arel.sql('COALESCE(appointments.realized_amount_cents, appointments.expected_amount_cents)')
    )
    rows.each_with_object(Hash.new(0)) do |(conversation_id, _appointment_id, cents), totals|
      totals[conversation_id] += cents || account.average_ticket_cents
    end
  end
end
