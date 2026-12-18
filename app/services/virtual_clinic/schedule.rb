# When a routine runs, in the clinic's time zone. A small format instead of
# RRULE (no new dependency):
# - `{ kind: 'once', date: 'AAAA-MM-DD', time: 'HH:MM' }`
# - `{ kind: 'daily', time: 'HH:MM' }`
# - `{ kind: 'weekly', weekdays: [1, 3], time: 'HH:MM' }` (1 = Monday … 7 = Sunday)
# - `{ kind: 'monthly', day: 1, time: 'HH:MM' }` (a day past the month's end runs on its last day)
class VirtualClinic::Schedule
  KINDS = %w[once daily weekly monthly].freeze
  TIME = /\A([01]\d|2[0-3]):[0-5]\d\z/
  HORIZON = 400

  def initialize(schedule, time_zone)
    @schedule = (schedule || {}).to_h.stringify_keys
    @zone = time_zone
  end

  # What is wrong with it, in words, or nil.
  def problem
    return I18n.t('virtual_clinic.routines.errors.kind') unless KINDS.include?(kind)
    return I18n.t('virtual_clinic.routines.errors.time') unless @schedule['time'].to_s.match?(TIME)
    return I18n.t('virtual_clinic.routines.errors.weekdays') if kind == 'weekly' && weekdays.empty?
    return I18n.t('virtual_clinic.routines.errors.day') if kind == 'monthly' && !day.between?(1, 31)

    I18n.t('virtual_clinic.routines.errors.date') if kind == 'once' && date.nil?
  end

  # The first run strictly after `time`, or nil (a past "once", or a broken schedule).
  def next_after(time)
    return if problem

    start = time.in_time_zone(@zone).to_date
    (0..HORIZON).each do |offset|
      candidate = at(start + offset)
      return candidate if candidate && candidate > time
    end
    nil
  end

  def describe(event_key: nil)
    return I18n.t("virtual_clinic.routines.events.#{event_key}") if event_key
    return '' if problem

    I18n.t("virtual_clinic.routines.describe.#{kind}", time: @schedule['time'], date: date&.strftime('%d/%m/%Y'), day: day,
                                                        weekdays: weekdays.map { |wday| I18n.t('date.abbr_day_names')[wday % 7] }.join(', '))
  end

  private

  def kind
    @schedule['kind'].to_s
  end

  def weekdays
    Array(@schedule['weekdays']).map(&:to_i).select { |wday| wday.between?(1, 7) }.uniq.sort
  end

  def day
    @schedule['day'].to_i
  end

  def date
    Date.iso8601(@schedule['date'].to_s)
  rescue Date::Error
    nil
  end

  # The run on `date`, if the schedule has one that day.
  def at(date)
    return unless matches?(date)

    hour, minute = @schedule['time'].split(':').map(&:to_i)
    @zone.local(date.year, date.month, date.day, hour, minute)
  end

  def matches?(date)
    case kind
    when 'once' then date == self.date
    when 'daily' then true
    when 'weekly' then weekdays.include?(date.cwday)
    else date.day == [day, date.end_of_month.day].min
    end
  end
end
