# What the Prontuário Auris (Padrão plan) adds to the agenda of any source: the clinic's units and
# active professionals (so the day view has a column for each, even an empty one), the blocked
# periods and, when the agenda comes from the clinic's external ERP or calendar, the appointments
# booked in the Agenda itself. Each appointment says whether the Agenda can change it (`editable`:
# not mirrored from an ERP).
class Agenda::NativeLayer
  def initialize(account)
    @account = account
  end

  def apply(result, from, to, external: false)
    appointments = result[:appointments]
    appointments += bookings.appointments(from, to, @account.appointments.where(erp_source_id: nil).where.not(created_via: nil)) if external
    result.merge(
      professionals: merged_professionals(result[:professionals]),
      appointments: appointments.map { |appointment| appointment.merge(editable: appointment[:editable] == true) },
      units: units,
      blocks: blocks(from, to)
    )
  end

  private

  def bookings
    @bookings ||= Agenda::Sources::Bookings.new(@account)
  end

  def units
    @units ||= @account.clinic_units.active.order(:name).map { |unit| { id: unit.id, name: unit.name, timezone: unit.timezone } }
  end

  def merged_professionals(listed)
    native = @account.professionals.active.includes(:professional_units).order(:name).map do |professional|
      { id: professional.id.to_s, name: professional.name, clinic_unit_ids: professional.professional_units.map(&:clinic_unit_id) }
    end
    native + listed.reject { |professional| native.any? { |item| item[:id] == professional[:id].to_s } }
  end

  def blocks(from, to)
    zone = Time.find_zone(Agenda::Sources::Bookings::TIME_ZONE)
    @account.schedule_blocks.overlapping(zone.parse(from.iso8601).beginning_of_day, zone.parse(to.iso8601).end_of_day)
            .includes(:clinic_unit, :professional).order(:starts_at).map do |block|
      {
        id: block.id, clinic_unit_id: block.clinic_unit_id, professional_id: block.professional_id&.to_s,
        professional_name: block.professional&.name, reason: block.reason,
        starts_at: block.starts_at.iso8601, ends_at: block.ends_at.iso8601
      }
    end
  end
end
