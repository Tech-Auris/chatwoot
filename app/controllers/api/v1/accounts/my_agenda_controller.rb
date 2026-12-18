# GET /my_agenda?date=yyyy-mm-dd: Minha agenda of the professional login, one day of their own
# appointments (never a colleague's) with the day's summary, their blocks and the unit-wide ones.
# The status actions go through the native appointment endpoints (NativeAppointmentPolicy).
class Api::V1::Accounts::MyAgendaController < Api::V1::Accounts::BaseController
  include ProfessionalOnly

  allow_professional :show

  def show
    render json: {
      date: day.iso8601,
      professional: professional_json,
      summary: summary,
      appointments: appointments.map { |appointment| appointment_json(appointment) },
      blocks: blocks.map { |block| block_json(block) }
    }
  end

  private

  def day
    @day ||= params[:date].present? ? Date.iso8601(params[:date].to_s) : zone.today
  rescue Date::Error
    @day = zone.today
  end

  def zone
    Time.find_zone(Agenda::Sources::Bookings::TIME_ZONE)
  end

  def period
    zone.parse(day.iso8601).all_day
  end

  def appointments
    @appointments ||= Current.account.appointments.where(professional_id: current_professional.id, scheduled_for: period)
                             .includes(:contact, :clinic_unit).order(:scheduled_for, :id).to_a
  end

  def blocks
    Current.account.schedule_blocks.overlapping(period.begin, period.end)
           .where(professional_id: current_professional.id)
           .or(Current.account.schedule_blocks.overlapping(period.begin, period.end)
                      .where(professional_id: nil, clinic_unit_id: current_professional.clinic_unit_ids))
           .includes(:clinic_unit).order(:starts_at)
  end

  # Agendados (all but the canceled), confirmados, atendidos and na recepção agora (arrived, not seen yet).
  def summary
    booked = appointments.reject(&:canceled?)
    {
      scheduled: booked.size,
      confirmed: booked.count(&:confirmed?),
      attended: booked.count(&:attended?),
      waiting: booked.count { |appointment| appointment.arrived_at.present? && Appointment::OPEN_STATUSES.include?(appointment.status) }
    }
  end

  def patient_ids
    @patient_ids ||= Current.account.patients.where(contact_id: appointments.map(&:contact_id)).pluck(:contact_id, :id).to_h
  end

  def professional_json
    units = current_professional.clinic_units.order(:name)
    { id: current_professional.id, name: current_professional.name, units: units.map { |unit| { id: unit.id, name: unit.name } } }
  end

  def appointment_json(appointment)
    {
      id: appointment.id, status: appointment.status, starts_at: appointment.scheduled_for&.iso8601,
      ends_at: appointment.finishes_at&.iso8601, arrived_at: appointment.arrived_at&.iso8601, walk_in: appointment.walk_in,
      patient_name: appointment.contact.name, patient_id: patient_ids[appointment.contact_id],
      procedure_name: appointment.procedure_name, clinic_unit_name: appointment.clinic_unit&.name, notes: appointment.notes,
      editable: Current.account.erp_enabled? && !appointment.mirrored?
    }
  end

  def block_json(block)
    {
      id: block.id, reason: block.reason, clinic_unit_name: block.clinic_unit.name, own: block.professional_id.present?,
      starts_at: block.starts_at.iso8601, ends_at: block.ends_at.iso8601
    }
  end
end
