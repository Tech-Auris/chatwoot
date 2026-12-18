# Times the native Agenda API takes: ISO 8601 with an offset ("2026-12-18T09:00:00-03:00" or
# "…Z"). A time without one is refused, since `Time.zone` is UTC and would read it as UTC.
module Agenda::TimeParam
  class Invalid < StandardError; end

  FORMAT = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})\z/

  def self.parse!(value, field)
    raise Invalid, I18n.t('agenda.errors.time_without_offset', field: field) unless FORMAT.match?(value.to_s)

    Time.iso8601(value.to_s).in_time_zone
  rescue ArgumentError
    raise Invalid, I18n.t('agenda.errors.time_without_offset', field: field)
  end
end
