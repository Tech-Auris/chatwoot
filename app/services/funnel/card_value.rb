# What a funnel card is worth, for the board, the column totals and the
# conversion events, when the account calculates revenue
# (AccountRevenueTracking). The value comes from the card's appointment:
#
# * before "Agendado": quantity × average ticket, only with "Valor estimado";
# * "Comparecimento (ganho)": the realized value of the attended
#   appointment, else its expected value;
# * other stages from "Agendado" on: the expected value of the appointment.
#
# A card without a value falls back to the average ticket as an estimate.
# Returns nil when there is nothing to show.
class Funnel::CardValue
  BOOKED_STAGE_NAME = 'Agendado'.freeze
  ATTENDED_STAGE_NAME = 'Comparecimento (ganho)'.freeze

  pattr_initialize [:account!, :stage!, :appointments!]

  def self.booked_position
    FunnelStage.active.find_by(name: BOOKED_STAGE_NAME)&.position
  end

  # `booked_position` is passed in when valuing many cards at once.
  def to_h(booked_position: self.class.booked_position)
    return unless account.revenue_tracking? && stage
    return estimate(forced: false) if booked_position && stage.position < booked_position

    attended_stage? ? realized_value : expected_value
  end

  private

  def attended_stage?
    stage.name == ATTENDED_STAGE_NAME
  end

  def expected_value
    expected = card_appointment&.expected_amount_cents
    expected ? { amount_cents: expected, kind: 'expected', expected_cents: expected } : estimate(forced: true)
  end

  def realized_value
    appointment = appointments.select(&:attended?).max_by(&:id) || card_appointment
    expected = appointment&.expected_amount_cents
    realized = appointment&.realized_amount_cents || expected
    realized ? { amount_cents: realized, kind: 'realized', expected_cents: expected } : estimate(forced: true)
  end

  # The appointment the card shows (the next open one), else the latest.
  def card_appointment
    open = appointments.select { |appointment| Appointment::OPEN_STATUSES.include?(appointment.status) }
    Appointment.next_of(open) || appointments.max_by(&:id)
  end

  def estimate(forced:)
    return unless account.average_ticket_cents.positive?
    return unless forced || account.revenue_estimate?

    { amount_cents: account.average_ticket_cents, kind: 'estimated', expected_cents: nil }
  end
end
