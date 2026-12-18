# The free slots of the agenda (Padrão plan), for the booking screen and for n8n: for each active
# professional in each unit (or the ones asked for), every `duration`-minute slot of the working
# windows (Agenda::Availability) from `from` to `to` (dates, both included) that is not blocked,
# not taken by an open appointment, not in the past and respects the unit's minimum notice.
#
# The Agenda Agent narrows them down with:
#   - `procedure`: only its unit, and only the professionals who perform it: the ones with an active
#     price line for it, or everyone in the unit when nobody has one (ClinicProcedure#performer_link_ids);
#   - `insurer` (+ `plan`): only the professionals who take it, with a price for the procedure
#     (Pricing::ResolveService, `not_covered` is left out); with a procedure each slot has its `price`;
#   - `patient_age`: the professional's age range;
#   - `weekdays` (0-6), `period` (manha < 12h, tarde 12-18h, noite >= 18h) and `after` ("HH:MM");
#   - `per_day` (per professional, unit and date) and `limit`, earliest first; `truncated?` tells
#     whether either left a slot out.
# With no slot, `empty_reason` says why and `next_available_date` looks ahead (up to 90 days).
class Agenda::SlotsService
  MAX_DAYS = 14
  MAX_DAYS_WITH_LIMIT = 31
  LOOKAHEAD_DAYS = 90
  PERIODS = { 'manha' => 0...12, 'tarde' => 12...18, 'noite' => 18...24 }.freeze

  pattr_initialize [:account!, :from!, :to!, :duration!,
                    { professional_id: nil, clinic_unit_id: nil, procedure: nil, insurer: nil, plan: nil, patient_age: nil,
                      weekdays: nil, period: nil, after: nil, limit: nil, per_day: nil }]

  def perform
    @perform ||= begin
      all = eligible_links.flat_map { |link| slots_of(link) }.sort_by { |time, slot| [time, slot[:professional_name]] }
      slots = per_day ? cap_per_day(all) : all
      slots = slots.first(limit) if limit
      @truncated = slots.size < all.size
      slots.map(&:last)
    end
  end

  def truncated?
    perform
    @truncated
  end

  # Why there is no slot: no_professional_for_procedure, no_professional_for_age, not_covered,
  # no_schedule (no working window in the period and filters) or fully_booked. nil with slots.
  def empty_reason
    return if perform.any?

    @empty_reason || (@had_windows ? 'fully_booked' : 'no_schedule')
  end

  # The first date with a free slot after `to`, up to LOOKAHEAD_DAYS from `from`, same filters.
  def next_available_date
    return unless empty_reason.in?(%w[fully_booked no_schedule])

    start = to + 1
    last = from + LOOKAHEAD_DAYS
    while start <= last
      finish = [start + (MAX_DAYS - 1), last].min
      slot = self.class.new(**search_args, from: start, to: finish, limit: 1).perform.first
      return Date.strptime(slot[:date], '%d/%m/%Y').iso8601 if slot

      start = finish + 1
    end
    nil
  end

  private

  def search_args
    { account: account, duration: duration, professional_id: professional_id, clinic_unit_id: clinic_unit_id, procedure: procedure,
      insurer: insurer, plan: plan, patient_age: patient_age, weekdays: weekdays, period: period, after: after }
  end

  def links
    scope = ProfessionalUnit.joins(:professional, :clinic_unit)
                            .where(professionals: { account_id: account.id, active: true }, clinic_units: { active: true })
                            .includes(:professional, :schedules, :insurer_rules, clinic_unit: :business_hours)
    scope = scope.where(professional_id: professional_id) if professional_id.present?
    scope = scope.where(clinic_unit_id: clinic_unit_id) if clinic_unit_id.present?
    scope = scope.where(clinic_unit_id: procedure.clinic_unit_id) if procedure
    scope.to_a
  end

  # The links left after each filter; the filter that empties the list is the empty reason.
  def eligible_links
    @prices = {}
    result = links
    result = narrow(result, 'no_professional_for_procedure') { |link| performers.nil? || performers.include?(link.id) } if procedure
    result = narrow(result, 'no_professional_for_age') { |link| age_fits?(link.professional) } if patient_age
    result = narrow(result, 'not_covered') { |link| priced?(link) } if procedure || insurer
    result
  end

  def narrow(list, reason, &)
    kept = list.select(&)
    @empty_reason ||= reason if list.any? && kept.empty?
    kept
  end

  def performers
    @performers ||= procedure.performer_link_ids
  end

  def age_fits?(professional)
    return true unless professional.age_scope == 'range'

    (professional.min_age.nil? || patient_age >= professional.min_age) && (professional.max_age.nil? || patient_age <= professional.max_age)
  end

  def priced?(link)
    return link.accepts?(insurer) if procedure.nil?

    price = Pricing::ResolveService.new(professional_unit: link, procedure: procedure, insurer: insurer, plan: plan).perform
    @prices[link.id] = { state: price[:state], amount: price[:amount_cents] && (price[:amount_cents] / 100.0) }
    price[:state] != 'not_covered'
  end

  def slots_of(link)
    availability = Agenda::Availability.new(link)
    windows = dates.flat_map { |date| availability.windows(date) }.sort
    return [] if windows.empty?

    @had_windows = true
    busy = busy_periods(availability, windows.first.first, windows.last.last)
    earliest = earliest_start(link.clinic_unit)
    windows.flat_map { |window| starts(*window) }.filter_map do |starts_at|
      ends_at = starts_at + duration.minutes
      [starts_at, slot(link, starts_at, ends_at)] if offered?(starts_at, ends_at, earliest, busy)
    end
  end

  def offered?(starts_at, ends_at, earliest, busy)
    starts_at >= earliest && wanted_time?(starts_at) && free?(busy, starts_at, ends_at)
  end

  def dates
    (from..to).select { |date| weekdays.blank? || weekdays.include?(date.wday) }
  end

  def wanted_time?(starts_at)
    return false if period && !PERIODS.fetch(period).cover?(starts_at.hour)

    after.nil? || starts_at.strftime('%H:%M') >= after
  end

  def cap_per_day(slots)
    counts = Hash.new(0)
    slots.select do |time, slot|
      key = [slot[:professional_id], slot[:clinic_unit_id], time.to_date]
      (counts[key] += 1) <= per_day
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
    slot = {
      professional_id: link.professional_id, professional_name: link.professional.name,
      clinic_unit_id: link.clinic_unit_id, clinic_unit_name: link.clinic_unit.name,
      starts_at: starts_at.iso8601, ends_at: ends_at.iso8601,
      **Agenda::LocalTime.fields(starts_at)
    }
    slot[:price] = @prices[link.id] if @prices.key?(link.id)
    slot
  end
end
