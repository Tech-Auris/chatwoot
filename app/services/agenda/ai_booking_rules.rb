# What Agenda::BookingService also refuses when the AI books (the Agenda Agent in n8n), on top of
# the screen's rules: a time inside the unit's minimum notice (`too_soon`), a procedure the AI
# doesn't book, an insurance payer without the insurer, an insurer without a price for the
# professional and, on a new booking, a second open appointment of the patient on the same day
# with the same professional or at the same time (`allow_duplicate` books it anyway). A taken,
# blocked or out-of-schedule time comes back with `alternatives`.
class Agenda::AiBookingRules
  ALTERNATIVES = 5
  ALTERNATIVE_DAYS = 14

  Refused = Agenda::BookingService::Refused

  pattr_initialize [:appointment!, :zone!, { items: nil, allow_duplicate: false }]

  def check!
    raise Refused, :too_soon if times_changed? && appointment.scheduled_for < Time.current + min_notice

    Array(items).each { |item| check_item!(item) }
    check_duplicate! if appointment.new_record? && !allow_duplicate
  end

  # Up to ALTERNATIVES free slots of the same professional and unit: the ones of the asked day
  # nearest to the asked time, then the next days', earliest first.
  def alternatives
    requested = appointment.scheduled_for
    day = requested.in_time_zone(zone).to_date
    same_day, later = slots_from(day).partition { |slot| Time.iso8601(slot[:starts_at]).in_time_zone(zone).to_date == day }
    (same_day.sort_by { |slot| [(Time.iso8601(slot[:starts_at]) - requested).abs, slot[:starts_at]] } + later).first(ALTERNATIVES)
  end

  private

  def check_item!(item)
    raise Refused, :procedure_not_ai_bookable unless item[:procedure].ai_bookable?
    raise Refused, :insurer_required if item[:payer] == 'insurance' && item[:insurer].nil?
    raise Refused, :insurer_not_accepted if item[:price][:state] == 'not_covered'
  end

  def times_changed?
    appointment.new_record? || appointment.changed.intersect?(%w[scheduled_for ends_at])
  end

  def min_notice
    (appointment.clinic_unit.min_booking_notice_minutes || 0).minutes
  end

  def check_duplicate!
    open = appointment.account.appointments.native.open.where(contact: appointment.contact)
    existing = open.where(professional_id: appointment.professional_id, scheduled_for: appointment.scheduled_for.in_time_zone(zone).all_day).first ||
               open.overlapping(appointment.scheduled_for, appointment.ends_at).first
    raise Refused.new(:patient_already_booked, status: :conflict, details: { appointment: existing }) if existing
  end

  def slots_from(day)
    Agenda::SlotsService.new(account: appointment.account, from: day, to: day + (ALTERNATIVE_DAYS - 1),
                             duration: ((appointment.ends_at - appointment.scheduled_for) / 60).round,
                             professional_id: appointment.professional_id, clinic_unit_id: appointment.clinic_unit_id).perform
  end
end
