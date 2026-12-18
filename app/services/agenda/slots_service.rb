# The free slots of the agenda (Padrão plan), for the booking screen and for n8n: for each active
# professional in each unit (or the ones asked for), every `duration`-minute slot of the working
# windows (Agenda::Availability) from `from` to `to` (dates, both included) that is not blocked,
# not taken by an open appointment, not in the past and respects the unit's minimum notice.
class Agenda::SlotsService
  MAX_DAYS = 14

  pattr_initialize [:account!, :from!, :to!, :duration!, { professional_id: nil, clinic_unit_id: nil }]

  def perform
    links.flat_map { |link| slots_of(link) }
  end

  private

  def links
    scope = ProfessionalUnit.joins(:professional, :clinic_unit)
                            .where(professionals: { account_id: account.id, active: true }, clinic_units: { active: true })
                            .includes(:professional, :schedules, clinic_unit: :business_hours)
    scope = scope.where(professional_id: professional_id) if professional_id.present?
    scope = scope.where(clinic_unit_id: clinic_unit_id) if clinic_unit_id.present?
    scope
  end

  def slots_of(link)
    availability = Agenda::Availability.new(link)
    windows = (from..to).flat_map { |date| availability.windows(date) }.sort
    return [] if windows.empty?

    busy = busy_periods(availability, windows.first.first, windows.last.last)
    earliest = earliest_start(link.clinic_unit)
    windows.flat_map { |window| starts(*window) }.filter_map do |starts_at|
      ends_at = starts_at + duration.minutes
      slot(link, starts_at, ends_at) if starts_at >= earliest && free?(busy, starts_at, ends_at)
    end
  end

  def earliest_start(unit)
    Time.current + (unit.min_booking_notice_minutes || 0).minutes
  end

  def free?(busy, starts_at, ends_at)
    busy.none? { |from_time, to_time| from_time < ends_at && to_time > starts_at }
  end

  def starts(window_start, window_end)
    times = []
    time = window_start
    while time + duration.minutes <= window_end
      times << time
      time += duration.minutes
    end
    times
  end

  def busy_periods(availability, starts_at, ends_at)
    availability.appointments(starts_at, ends_at).map { |appointment| [appointment.scheduled_for, appointment.finishes_at] } +
      availability.blocks(starts_at, ends_at).pluck(:starts_at, :ends_at)
  end

  def slot(link, starts_at, ends_at)
    {
      professional_id: link.professional_id,
      professional_name: link.professional.name,
      clinic_unit_id: link.clinic_unit_id,
      starts_at: starts_at.iso8601,
      ends_at: ends_at.iso8601
    }
  end
end
