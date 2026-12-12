# Validates a `recurrence_rule` jsonb (frequency, interval, week_days,
# monthly_*, end_type, end_date, end_count), shared by recurring scheduled
# messages and recurring campaigns so both accept exactly the same rules.
module RecurrenceRuleValidatable
  extend ActiveSupport::Concern

  FREQUENCIES = %w[daily weekly monthly yearly].freeze
  END_TYPES = %w[never on_date after_count].freeze
  MONTHLY_TYPES = %w[day_of_month day_of_week].freeze

  private

  def validate_recurrence_rule_fields(rule)
    rule = rule.with_indifferent_access
    validate_frequency(rule)
    validate_interval(rule)
    validate_weekly_fields(rule) if rule[:frequency] == 'weekly'
    validate_monthly_fields(rule) if rule[:frequency] == 'monthly'
    validate_end_type(rule)
  end

  def validate_frequency(rule)
    errors.add(:recurrence_rule, 'must have a valid frequency') unless rule[:frequency].in?(FREQUENCIES)
  end

  def validate_interval(rule)
    interval = rule[:interval]
    errors.add(:recurrence_rule, 'must have an interval >= 1') unless interval.is_a?(Integer) && interval >= 1
  end

  def validate_weekly_fields(rule)
    week_days = rule[:week_days]
    return errors.add(:recurrence_rule, 'must have week_days for weekly frequency') if week_days.blank? || !week_days.is_a?(Array)

    errors.add(:recurrence_rule, 'week_days must contain values between 0-6') unless week_days.all? { |d| d.is_a?(Integer) && d.between?(0, 6) }
  end

  def validate_monthly_fields(rule)
    errors.add(:recurrence_rule, 'must have a valid monthly_type') unless rule[:monthly_type].in?(MONTHLY_TYPES)
    return unless rule[:monthly_type] == 'day_of_week'

    errors.add(:recurrence_rule, 'must have monthly_week for day_of_week type') unless rule[:monthly_week].is_a?(Integer)
    errors.add(:recurrence_rule, 'must have monthly_weekday (0-6) for day_of_week type') unless rule[:monthly_weekday].is_a?(Integer) &&
                                                                                                rule[:monthly_weekday].between?(0, 6)
  end

  def validate_end_type(rule)
    end_type = rule[:end_type]
    errors.add(:recurrence_rule, 'must have a valid end_type') unless end_type.in?(END_TYPES)

    case end_type
    when 'on_date'
      validate_end_date(rule[:end_date])
    when 'after_count'
      end_count = rule[:end_count]
      errors.add(:recurrence_rule, 'must have end_count >= 1 for after_count end_type') unless end_count.is_a?(Integer) && end_count >= 1
    end
  end

  def validate_end_date(end_date)
    return errors.add(:recurrence_rule, 'must have an end_date for on_date end_type') if end_date.blank?

    Date.iso8601(end_date)
  rescue ArgumentError
    errors.add(:recurrence_rule, 'end_date must be a valid ISO8601 date (YYYY-MM-DD)')
  end
end
