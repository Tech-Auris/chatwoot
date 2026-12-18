# The agenda of an account with no ERP or calendar the screen can read: the
# `appointments` table, i.e. what the AI booked and the sweep keeps up to date.
# Same shape as any other source; an appointment with a conversation carries
# it (the AI booked it). On the Padrão plan the Agenda books here too, so each
# appointment also brings what the Agenda shows and edits (Agenda::NativeLayer).
class Agenda::Sources::Bookings < Agenda::Source
  TIME_ZONE = 'America/Sao_Paulo'.freeze

  def initialize(account)
    super(nil)
    @account = account
  end

  def agenda(from, to)
    result = { professionals: professionals, appointments: appointments(from, to), complete: true }
    @account.erp_enabled? ? Agenda::NativeLayer.new(@account).apply(result, from, to) : result
  end

  # The professionals the bookings mention.
  def professionals
    @account.appointments.where.not(professional_name: [nil, ''])
            .distinct.pluck(:professional_external_id, :professional_name)
            .map { |id, name| { id: (id.presence || name).to_s, name: name } }
  end

  def appointments(from, to, scope = @account.appointments)
    zone = Time.find_zone(TIME_ZONE)
    scope.includes(:contact, :conversation, :clinic_unit)
         .where(scheduled_for: zone.parse(from.iso8601).beginning_of_day..zone.parse(to.iso8601).end_of_day)
         .order(:scheduled_for)
         .map { |appointment| appointment_of(appointment) }
  end

  private

  def appointment_of(appointment)
    {
      id: appointment.id.to_s,
      starts_at: appointment.scheduled_for.iso8601,
      ends_at: appointment.ends_at&.iso8601,
      patient_name: appointment.contact.name.presence,
      professional_id: professional_key(appointment),
      professional_name: appointment.professional_name,
      procedure_name: appointment.procedure_name,
      status: appointment.status,
      auris_conversation_id: appointment.conversation&.display_id
    }.merge(native_fields(appointment))
  end

  def professional_key(appointment)
    (appointment.professional_id || appointment.professional_external_id.presence || appointment.professional_name).to_s.presence
  end

  def native_fields(appointment)
    {
      appointment_id: appointment.id, editable: @account.erp_enabled? && !appointment.mirrored?,
      created_via: appointment.created_via, arrived_at: appointment.arrived_at&.iso8601, walk_in: appointment.walk_in,
      clinic_unit_id: appointment.clinic_unit_id, clinic_unit_name: appointment.clinic_unit&.name, notes: appointment.notes,
      cancel_reason: appointment.cancel_reason, contact_id: appointment.contact_id,
      expected_amount: appointment.expected_amount_cents && (appointment.expected_amount_cents / 100.0)
    }
  end
end
