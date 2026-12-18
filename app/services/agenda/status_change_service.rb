# An action of the Agenda on a native appointment (Padrão plan): confirm, arrive ("Chegou", only
# the time; the status stays open), attend, no_show or cancel (with the reason). Confirming,
# attending and no-show move the linked conversation in the funnel (Agenda::FunnelSync);
# cancelling doesn't, since a cancellation may still turn into a new date and the team decides.
# Attending also creates the receivables of the appointment (Receivables::CreateFromAppointmentService).
#
# Confirming and cancelling are idempotent: an appointment already confirmed (or canceled) comes
# back as it is, without moving the funnel again; one already closed (attended, no-show, canceled)
# can't be confirmed, nor an attended or no-show one canceled (`appointment_closed`). The AI
# (`ai`) may cancel without a reason: it gets "Cancelado pelo paciente pela conversa".
class Agenda::StatusChangeService
  ACTIONS = {
    'confirm' => { status: 'confirmed' },
    'arrive' => { time: :arrived_at },
    'attend' => { status: 'attended', time: :attended_at },
    'no_show' => { status: 'no_show' },
    'cancel' => { status: 'canceled' }
  }.freeze

  pattr_initialize [:appointment!, :action!, { user: nil, reason: nil, ai: false }]

  def perform # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    change = ACTIONS.fetch(action)
    return appointment if change[:status].in?(%w[confirmed canceled]) && appointment.status == change[:status]
    raise Agenda::BookingService::Refused, :appointment_closed if closed_for?(action)
    raise Agenda::BookingService::Refused, :cancel_reason_required if action == 'cancel' && cancel_reason.blank?

    Appointment.transaction do
      apply(change)
      appointment.save!
      Receivables::CreateFromAppointmentService.new(appointment: appointment, user: user).perform if action == 'attend'
      Agenda::FunnelSync.move(appointment, user: user) if change[:status]
    end
    appointment
  end

  private

  def closed_for?(action)
    (action == 'confirm' && appointment.status.in?(Agenda::BookingService::CLOSED_STATUSES)) ||
      (action == 'cancel' && appointment.status.in?(%w[attended no_show]))
  end

  def cancel_reason
    reason.presence || (ai && I18n.t('agenda.ai_cancel_reason', locale: appointment.account.locale.presence || I18n.default_locale))
  end

  def apply(change)
    appointment.status = change[:status] if change[:status]
    appointment[change[:time]] ||= Time.current if change[:time]
    appointment.cancel_reason = cancel_reason if action == 'cancel'
  end
end
