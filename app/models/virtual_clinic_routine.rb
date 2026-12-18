# A routine of Auris Agents (Padrão plan): an AI teammate does `prompt` on
# its own, at the time of `schedule` (in the clinic's time zone) or when
# `event_key` happens (T08), as its owner (their access profile, skills and
# memory). The AI only proposes it; it is saved after the person confirms.
# Paused after 3 failures in a row, turned off when the owner leaves the
# account, and VirtualClinic::RoutineSchedulerJob runs the due ones.
class VirtualClinicRoutine < ApplicationRecord
  MAX_FAILURES = 3
  EVENTS = %w[appointment_cancelled no_show send_failed agenda_full].freeze

  belongs_to :account
  belongs_to :owner, class_name: 'User'
  has_many :runs, class_name: 'VirtualClinicRoutineRun', foreign_key: :routine_id, dependent: :nullify, inverse_of: :routine

  enum :trigger_type, { schedule: 0, event: 1 }, prefix: :on
  enum :status, { active: 0, paused: 1, disabled: 2, finished: 3 }

  validates :agent_key, :prompt, presence: true
  validates :prompt, length: { maximum: 1000 }
  validates :event_key, inclusion: { in: EVENTS }, if: :on_event?
  validate :schedule_valid, if: :on_schedule?
  validate :prompt_allowed
  validate :within_limit, on: :create

  before_validation :set_next_run, if: -> { on_schedule? && (new_record? || will_save_change_to_schedule?) }

  scope :due, ->(now = Time.current) { active.on_schedule.where(next_run_at: ..now) }

  def time_zone
    ActiveSupport::TimeZone[timezone.presence || account.reporting_timezone.presence || 'America/Sao_Paulo']
  end

  # The next time after this one, or nil when it was the only one.
  def following_run(after = Time.current)
    VirtualClinic::Schedule.new(schedule, time_zone).next_after(after)
  end

  # A failed run: paused after MAX_FAILURES in a row.
  def failed!
    increment(:consecutive_failures)
    self.status = :paused if consecutive_failures >= MAX_FAILURES
    save!
  end

  def as_json(*)
    { id: id, agent_key: agent_key, prompt: prompt, trigger_type: trigger_type, schedule: schedule, event_key: event_key,
      next_run_at: next_run_at&.to_i, last_run_at: last_run_at&.to_i, status: status, silent: silent,
      consecutive_failures: consecutive_failures, owner_id: owner_id, owner_name: owner&.available_name,
      description: description, cost_usd: runs.sum(:cost_usd).to_f.round(4), runs_count: runs.count }
  end

  def description
    VirtualClinic::Schedule.new(schedule, time_zone).describe(event_key: on_event? ? event_key : nil)
  end

  private

  def set_next_run
    self.next_run_at = following_run
  end

  def schedule_valid
    problem = VirtualClinic::Schedule.new(schedule, time_zone).problem
    errors.add(:schedule, problem) if problem
  end

  def prompt_allowed
    VirtualClinic::ContentGuard.problems(prompt).each { |kind| errors.add(:prompt, VirtualClinic::ContentGuard.message(kind)) }
  end

  def within_limit
    return if account.nil? || account.virtual_clinic_routines.where(status: :active).count < VirtualClinic::Limits.routines

    errors.add(:base, I18n.t('virtual_clinic.routines.errors.limit', max: VirtualClinic::Limits.routines))
  end
end
