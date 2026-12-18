# A consultation a clinic booked for a lead, as n8n reports it when it moves
# the funnel (see Funnel::AppointmentUpsertService). A lead may hold any number
# of them; `erp_source` + `external_id` identify one in the clinic's ERP or
# calendar, so resending the same booking updates it instead of adding another.
class Appointment < ApplicationRecord
  OPEN_STATUSES = %w[scheduled rescheduled confirmed].freeze

  belongs_to :account
  belongs_to :conversation
  belongs_to :contact
  belongs_to :erp_source, optional: true
  has_many :procedures, class_name: 'AppointmentProcedure', dependent: :destroy

  enum :status, { scheduled: 0, rescheduled: 1, confirmed: 2, attended: 3, no_show: 4, canceled: 5 }

  scope :open, -> { where(status: OPEN_STATUSES) }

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
