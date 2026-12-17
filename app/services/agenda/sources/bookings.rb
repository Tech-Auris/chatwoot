# The agenda of an account with no ERP or calendar the screen can read: the
# `appointments` table, i.e. what the AI booked and the sweep keeps up to date.
# Same shape as any other source; every appointment carries its conversation,
# since all of them came from one.
class Agenda::Sources::Bookings < Agenda::Source
  TIME_ZONE = 'America/Sao_Paulo'.freeze

  def initialize(account)
    super(nil)
    @account = account
  end

  def agenda(from, to)
    { professionals: professionals, appointments: appointments(from, to), complete: true }
  end

  # The professionals the bookings mention.
  def professionals
    @account.appointments.where.not(professional_name: [nil, ''])
            .distinct.pluck(:professional_external_id, :professional_name)
            .map { |id, name| { id: (id.presence || name).to_s, name: name } }
  end

  def appointments(from, to)
    zone = Time.find_zone(TIME_ZONE)
    @account.appointments.includes(:contact, :conversation)
            .where(scheduled_for: zone.parse(from.iso8601).beginning_of_day..zone.parse(to.iso8601).end_of_day)
            .order(:scheduled_for)
            .map { |appointment| appointment_of(appointment) }
  end

  private

  def appointment_of(appointment)
    {
      id: appointment.id.to_s,
      starts_at: appointment.scheduled_for.iso8601,
      ends_at: nil,
      patient_name: appointment.contact.name.presence,
      professional_id: (appointment.professional_external_id.presence || appointment.professional_name).to_s.presence,
      professional_name: appointment.professional_name,
      procedure_name: appointment.procedure_name,
      status: appointment.status,
      auris_conversation_id: appointment.conversation.display_id
    }
  end
end
