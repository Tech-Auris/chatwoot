# Local time and working hours of a conversation's inbox for the Tabela de
# horários and Espera blocks. An inbox without working hours enabled counts as
# always open, and so does a run without conversation ("Uma execução só"),
# which goes by the account's time zone.
class Flows::Clock
  SCAN_DAYS = 14

  def initialize(inbox, account: inbox&.account)
    @inbox = inbox
    @account = account
  end

  def zone
    @inbox&.timezone.presence || @account&.reporting_timezone.presence || 'America/Sao_Paulo'
  end

  def now
    Time.current.in_time_zone(zone)
  end

  def open_at?(time)
    return true unless @inbox&.working_hours_enabled?

    hour = working_hours[time.wday]
    return false if hour.nil? || hour.closed_all_day?
    return true if hour.open_all_day?

    minutes = (time.hour * 60) + time.min
    minutes >= opening_minutes(hour) && minutes < closing_minutes(hour)
  end

  # The time the inbox next opens: `from` itself when already open.
  def next_opening(from = now)
    return from if open_at?(from)

    (0..SCAN_DAYS).each do |offset|
      day = (from + offset.days).beginning_of_day
      hour = working_hours[day.wday]
      next if hour.nil? || hour.closed_all_day?

      opening = hour.open_all_day? ? day : day.change(hour: hour.open_hour, min: hour.open_minutes)
      return opening if opening > from
    end
    nil
  end

  # The next occurrence of `hh:mm` local time after now, optionally skipping weekends.
  def next_time(hhmm, weekdays_only: false)
    hour, min = hhmm.to_s.split(':').map(&:to_i)
    candidate = now.change(hour: hour, min: min)
    candidate += 1.day while candidate <= now || (weekdays_only && (candidate.saturday? || candidate.sunday?))
    candidate
  end

  private

  def working_hours
    @working_hours ||= @inbox.working_hours.index_by(&:day_of_week)
  end

  def opening_minutes(hour)
    (hour.open_hour * 60) + hour.open_minutes
  end

  def closing_minutes(hour)
    (hour.close_hour * 60) + hour.close_minutes
  end
end
