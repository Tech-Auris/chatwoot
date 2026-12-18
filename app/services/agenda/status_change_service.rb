# An action of the Agenda on a native appointment (Padrão plan): confirm, arrive ("Chegou", only
# the time; the status stays open), attend, no_show or cancel (with the reason). Confirming,
# attending and no-show move the linked conversation in the funnel (Agenda::FunnelSync);
# cancelling doesn't, since a cancellation may still turn into a new date and the team decides.
# Attending also creates the receivables of the appointment (Receivables::CreateFromAppointmentService).
class Agenda::StatusChangeService
  ACTIONS = {
    'confirm' => { status: 'confirmed' },
    'arrive' => { time: :arrived_at },
    'attend' => { status: 'attended', time: :attended_at },
    'no_show' => { status: 'no_show' },
    'cancel' => { status: 'canceled' }
  }.freeze

  pattr_initialize [:appointment!, :action!, { user: nil, reason: nil }]

  def perform
    change = ACTIONS.fetch(action)
    raise Agenda::BookingService::Refused, :cancel_reason_required if action == 'cancel' && reason.blank?

    Appointment.transaction do
      apply(change)
      appointment.save!
      Receivables::CreateFromAppointmentService.new(appointment: appointment, user: user).perform if action == 'attend'
      Agenda::FunnelSync.move(appointment, user: user) if change[:status]
    end
    appointment
  end

  private

  def apply(change)
    appointment.status = change[:status] if change[:status]
    appointment[change[:time]] ||= Time.current if change[:time]
    appointment.cancel_reason = reason if action == 'cancel'
  end
end
