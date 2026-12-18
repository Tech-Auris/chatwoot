# The pt-BR wording of the clinic context (Clinic::ContextSerializer): weekday names, times and the
# compact business hours. Always pt-BR, whatever the account locale: it is what the AI reads.
module Clinic::ContextText
  LOCALE = :pt_BR

  private

  # "segunda a sexta, 8h às 18h; sábado, 8h às 12h": consecutive days with the same hours together.
  def hours_summary(hours)
    runs = hours.map { |hour| [hour.weekday, hours_text(hour)] }.slice_when do |(day, text), (next_day, next_text)|
      next_day != day + 1 || next_text != text
    end
    runs.map { |run| "#{days_text(run.map(&:first))}, #{run.first.last}" }.join('; ').presence
  end

  def hours_text(hour)
    text = t('hours_range', opens: short_clock(hour.opens_at), closes: short_clock(hour.closes_at))
    hour.note.present? ? "#{text} (#{hour.note})" : text
  end

  def days_text(days)
    names = days.map { |day| weekday_name(day).downcase }
    return names.first if names.one?
    return t('two_days', first: names.first, last: names.last) if names.size == 2

    t('day_range', first: names.first, last: names.last)
  end

  def weekday_name(weekday)
    t("weekdays.#{weekday}")
  end

  def clock(time)
    time&.strftime('%H:%M')
  end

  # 8:00 => "8h", 8:30 => "8h30".
  def short_clock(time)
    time.min.zero? ? "#{time.hour}h" : "#{time.hour}h#{time.strftime('%M')}"
  end

  def t(key, **)
    I18n.t("clinic_context.#{key}", locale: LOCALE, **)
  end
end
