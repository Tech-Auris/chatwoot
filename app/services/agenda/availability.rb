# When a professional can be booked in a unit: their weekly schedule there (ProfessionalSchedule,
# in the unit's time zone) cut to the unit's business hours, minus the blocks (theirs, or the whole
# unit's) and their open appointments in any unit (native, or still in the clinic's ERP). Read by Agenda::SlotsService (free slots) and
# Agenda::BookingService (whether a time can be booked without being a walk-in).
class Agenda::Availability
  attr_reader :professional_unit

  delegate :clinic_unit, to: :professional_unit

  def initialize(professional_unit)
    @professional_unit = professional_unit
  end

  def zone
    @zone ||= Time.find_zone(clinic_unit.timezone) || Time.find_zone('America/Sao_Paulo')
  end

  # The working windows of a date, as [starts_at, ends_at] times.
  def windows(date)
    professional_unit.schedules.select { |schedule| schedule.weekday == date.wday }.filter_map do |schedule|
      starts_at = at(date, schedule.starts_at)
      ends_at = at(date, schedule.ends_at)
      hours = business_hour(date.wday)
      if hours
        return [] unless hours.active?

        starts_at = [starts_at, at(date, hours.opens_at)].max
        ends_at = [ends_at, at(date, hours.closes_at)].min
      end
      [starts_at, ends_at] if starts_at < ends_at
    end
  end

  def within_schedule?(starts_at, ends_at)
    date = starts_at.in_time_zone(zone).to_date
    windows(date).any? { |from, to| starts_at >= from && ends_at <= to }
  end

  def blocks(starts_at, ends_at)
    ScheduleBlock.where(account_id: clinic_unit.account_id)
                 .holding_for(professional_unit.professional_id, clinic_unit.id)
                 .overlapping(starts_at, ends_at)
  end

  # The professional's native appointments plus the ones still in the clinic's ERP (also the one it used
  # before migrating), matched by the professional's ERP code: those block the time but never show in the API.
  def appointments(starts_at, ends_at, except_id: nil)
    scope = Appointment.native.where(professional_id: professional_unit.professional_id)
    code = professional_unit.professional.integration_code.presence
    scope = scope.or(Appointment.where(account_id: clinic_unit.account_id, professional_external_id: code).where.not(erp_source_id: nil)) if code
    scope.where.not(id: except_id).overlapping(starts_at, ends_at)
  end

  # Why [starts_at, ends_at) can't be booked: :conflict, :blocked or :outside_schedule; nil when free.
  def problem(starts_at, ends_at, except_id: nil)
    return :conflict if appointments(starts_at, ends_at, except_id: except_id).exists?
    return :blocked if blocks(starts_at, ends_at).exists?

    :outside_schedule unless within_schedule?(starts_at, ends_at)
  end

  private

  def at(date, time_of_day)
    zone.local(date.year, date.month, date.day, time_of_day.hour, time_of_day.min)
  end

  def business_hour(weekday)
    clinic_unit.business_hours.find { |hour| hour.weekday == weekday }
  end
end
