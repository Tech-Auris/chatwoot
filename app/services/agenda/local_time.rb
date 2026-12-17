# The ready-made date fields the native Agenda API adds next to an ISO time, so the AI never works
# out a date: `date` (dd/mm/yyyy), `weekday` (dom, seg, ter, qua, qui, sex, sab) and `time` (HH:MM),
# all in the time zone the time is given in (the unit's). `weekdays` reads the same names (or the
# numbers 0-6, Sunday = 0) back, for the slots filter.
module Agenda::LocalTime
  WEEKDAYS = %w[dom seg ter qua qui sex sab].freeze

  def self.fields(time)
    { date: time.strftime('%d/%m/%Y'), weekday: WEEKDAYS[time.wday], time: time.strftime('%H:%M') }
  end

  # "seg,qua" or "1,3" → [1, 3]; unknown names are left out.
  def self.weekdays(text)
    text.to_s.split(',').filter_map do |item|
      item = I18n.transliterate(item.strip.downcase)
      item.match?(/\A[0-6]\z/) ? item.to_i : WEEKDAYS.index(item.first(3))
    end.uniq
  end
end
