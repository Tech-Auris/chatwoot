# Column totals of the funnel board: the sum of every card's value
# (Funnel::CardValue) in each stage, not only the loaded page. One query for
# the cards and one for their appointments; empty when the account does not
# calculate revenue.
class Funnel::StageAmounts
  pattr_initialize [:account!, :conversations!, :stages!]

  def perform
    return {} unless account.revenue_tracking?

    stages_by_id = stages.index_by(&:id)
    booked_position = Funnel::CardValue.booked_position
    cards.each_with_object({}) do |(id, stage_id), totals|
      value = Funnel::CardValue.new(account: account, stage: stages_by_id[stage_id], appointments: appointments[id] || [])
                               .to_h(booked_position: booked_position)
      totals[stage_id] = (totals[stage_id] || 0) + value[:amount_cents] if value
    end
  end

  private

  def cards
    conversations.unscope(:includes).pluck(:id, :funnel_stage_id)
  end

  def appointments
    @appointments ||= Appointment.where(conversation_id: conversations.unscope(:includes).select(:id)).group_by(&:conversation_id)
  end
end
