# Functions for the variables of the flow texts and the Webhook body, in the
# account's time zone (Flows::Text): dates moved and shown the Brazilian way,
# digits only, SHA-256 (what Meta asks for phones and e-mails, and safer for
# partners) and JSON-quoted values for request bodies.
#   {{ 'now' | add_days: 3 | date_br }}
#   {{ appointment.starts_at | add_hours: -2 | datetime_br }}
#   {{ contact.phone_number | digits | sha256 }}
module Flows::LiquidFilters
  def add_days(input, days) = shift(input, days.to_i.days)
  def add_hours(input, hours) = shift(input, hours.to_i.hours)
  def add_minutes(input, minutes) = shift(input, minutes.to_i.minutes)

  def date_br(input)
    flow_time(input)&.strftime('%d/%m/%Y') || input
  end

  def datetime_br(input)
    flow_time(input)&.strftime('%d/%m/%Y %H:%M') || input
  end

  def digits(input)
    input.to_s.gsub(/\D/, '')
  end

  # Trimmed and lower-cased first, as Meta normalizes before hashing.
  def sha256(input)
    value = input.to_s.strip.downcase
    value.empty? ? '' : Digest::SHA256.hexdigest(value)
  end

  def json(input)
    (input.is_a?(Time) ? input.iso8601 : input).to_json
  end

  private

  def shift(input, amount)
    time = flow_time(input)
    time ? time + amount : input
  end

  def flow_time(input)
    case input
    when Time, DateTime, Date then input.in_time_zone
    when 'now' then Time.current
    when 'today' then Time.current.beginning_of_day
    when String then Time.zone.parse(input)
    end
  rescue ArgumentError
    nil
  end
end
