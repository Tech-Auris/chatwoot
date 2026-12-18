# How complete a unit is for the secretary AI (0–100), and what is missing. A critical field left
# blank is shown in red on the screen: the AI says nothing about it and hands over to the team.
class ClinicUnits::Completeness
  CHECKS = {
    business_hours: { weight: 3, critical: true, filled: ->(unit) { unit.business_hours.any?(&:active?) } },
    late_tolerance_minutes: { weight: 2, critical: true, filled: ->(unit) { !unit.late_tolerance_minutes.nil? } },
    cancellation_policy: { weight: 2, critical: true, filled: ->(unit) { unit.cancellation_policy_state != 'unset' } },
    insurance_acceptance: { weight: 2, critical: true, filled: ->(unit) { unit.insurance_acceptance != 'unset' } },
    rescheduling_policy: { weight: 1, critical: false, filled: ->(unit) { unit.rescheduling_policy_state != 'unset' } },
    no_show_policy: { weight: 1, critical: false, filled: ->(unit) { unit.no_show_policy_state != 'unset' } },
    not_performed: { weight: 1, critical: false, filled: ->(unit) { unit.not_performed_state != 'unset' } },
    email: { weight: 1, critical: false, filled: ->(unit) { unit.email.present? } },
    phones: { weight: 1, critical: false, filled: ->(unit) { unit.phones.present? } },
    address: { weight: 1, critical: false, filled: ->(unit) { unit.street.present? && unit.city.present? } },
    arrival_advance_minutes: { weight: 1, critical: false, filled: ->(unit) { !unit.arrival_advance_minutes.nil? } },
    min_booking_notice_minutes: { weight: 1, critical: false, filled: ->(unit) { !unit.min_booking_notice_minutes.nil? } }
  }.freeze

  def initialize(unit)
    @unit = unit
  end

  def as_json(*)
    { score: score, missing: missing.map { |key| { field: key, critical: CHECKS[key][:critical] } } }
  end

  def score
    total = CHECKS.values.sum { |check| check[:weight] }
    done = CHECKS.sum { |key, check| missing.include?(key) ? 0 : check[:weight] }
    (done * 100 / total.to_f).round
  end

  def missing
    @missing ||= CHECKS.reject { |_key, check| check[:filled].call(@unit) }.keys
  end
end
