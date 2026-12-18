# A consultation a clinic booked for a lead, as n8n reports it when it moves
# the funnel (see Funnel::AppointmentUpsertService). A lead may hold any number
# of them; `erp_source` + `external_id` identify one in the clinic's ERP or
# calendar, so resending the same booking updates it instead of adding another.
#
# On the Prontuário Auris (Padrão plan) the Agenda also books here (Agenda::BookingService): a
# native appointment points at the professional, the unit and the procedures of the clinic
# registry, has an end (`ends_at`) and may have no conversation (booked at the front desk).
# The text fields (`professional_name`, `procedure_name`, …) are still filled for the n8n
# reminders and the reports. "Chegou" is `arrived_at` on an open appointment, not a status.
# One mirrored from the clinic's external ERP (`erp_source_id`) is never edited by the Agenda.
class Appointment < ApplicationRecord
  OPEN_STATUSES = %w[scheduled rescheduled confirmed].freeze
  # The length assumed for an appointment without an end (the sync only sends the start).
  DEFAULT_DURATION = 30.minutes

  belongs_to :account
  belongs_to :conversation, optional: true
  belongs_to :contact
  belongs_to :erp_source, optional: true
  belongs_to :professional, optional: true
  belongs_to :clinic_unit, optional: true
  has_many :procedures, class_name: 'AppointmentProcedure', dependent: :destroy
  has_many :clinical_records, dependent: :nullify

  enum :status, { scheduled: 0, rescheduled: 1, confirmed: 2, attended: 3, no_show: 4, canceled: 5 }
  enum :created_via, { ai: 0, reception: 1, professional: 2, external: 3 }, prefix: :via

  scope :open, -> { where(status: OPEN_STATUSES) }
  # Booked in the native Agenda (ERP Auris): never mirrored from an ERP nor reported by the n8n funnel sync,
  # which leaves `created_via` empty. The Agenda API only ever reads and writes these.
  scope :native, -> { where(erp_source_id: nil).where.not(created_via: nil) }
  # Open appointments overlapping [starts_at, ends_at).
  scope :overlapping, lambda { |starts_at, ends_at|
    open.where('appointments.scheduled_for < ?', ends_at)
        .where('COALESCE(appointments.ends_at, appointments.scheduled_for + ?::interval) > ?', "#{DEFAULT_DURATION.to_i} seconds", starts_at)
  }

  def mirrored?
    erp_source_id.present?
  end

  def finishes_at
    ends_at || (scheduled_for && (scheduled_for + DEFAULT_DURATION))
  end

  # Event routines of the AI team (VirtualClinic::RoutineEvents).
  ROUTINE_EVENTS = { 'canceled' => 'appointment_cancelled', 'no_show' => 'no_show' }.freeze
  after_commit :publish_routine_event, on: %i[create update], if: -> { saved_change_to_status? && ROUTINE_EVENTS.key?(status) }

  # The one the funnel card highlights among a lead's open appointments: the
  # nearest upcoming, else the latest one (overdue or still undated).
  def self.next_of(appointments)
    upcoming = appointments.select { |a| a.scheduled_for&.future? }
    upcoming.min_by(&:scheduled_for) || appointments.max_by { |a| a.scheduled_for || a.created_at }
  end

  private

  def publish_routine_event
    VirtualClinic::RoutineEvents.publish(account, ROUTINE_EVENTS[status], subject_id: id)
  end
end
