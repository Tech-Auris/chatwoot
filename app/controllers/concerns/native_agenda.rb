# Shared by the native Agenda endpoints (appointments, slots, blocks, catalog): the plan check of
# NativeAppointmentPolicy answered with 403 (Free plan, an appointment mirrored from the clinic's ERP,
# or someone else's agenda for a professional login), and the booking refusals answered with their
# status (422, or 409 for the AI's conflicts) and a `code` the screen and n8n read (`conflict`,
# `blocked`, `outside_schedule`, … see Agenda::BookingService), plus their details (`alternatives`,
# the patient's `appointment`).
#
# `ai_caller?`: the request comes from the account's AI user (the Agenda Agent in n8n), so the
# AI rules apply even when n8n forgets to send `created_via`/`for`.
#
# `with_idempotency`: a POST with the `Idempotency-Key` header runs once per account, action and
# key for 24h. The key is taken in Redis (`SET NX`, "pending") before the work and then holds the
# appointment id: a repeat answers that appointment with `idempotent_replay: true`, a repeat while
# the first is still running answers 409 `request_in_progress`, and a failure frees the key.
module NativeAgenda
  extend ActiveSupport::Concern

  IDEMPOTENCY_TTL = 24.hours.to_i
  PENDING = 'pending'.freeze

  included do
    rescue_from Agenda::BookingService::Refused, with: :render_refused
    rescue_from Agenda::TimeParam::Invalid, with: :render_invalid_time
  end

  private

  def authorize_native(record, query)
    policy = NativeAppointmentPolicy.new(pundit_user, record)
    return if policy.public_send(query)

    render_native_refusal(refusal_key(record))
  end

  def refusal_key(record)
    return 'mirrored_read_only' if record.is_a?(Appointment) && record.mirrored?
    return 'not_own' if Current.account.erp_enabled? && Current.account_user&.professional?

    'padrao_only'
  end

  def render_native_refusal(key)
    render json: { error: I18n.t("agenda.errors.#{key}"), code: key }, status: :forbidden
  end

  # The time zone dates are read in: the unit's asked for, else the only active unit's, else the
  # account's.
  def agenda_zone(clinic_unit_id)
    units = Current.account.clinic_units.active
    unit = if clinic_unit_id.present?
             units.find_by(id: clinic_unit_id.to_s.split(',').first)
           else
             units.limit(2).to_a.then do |list|
               list.first if list.one?
             end
           end
    Time.find_zone(unit&.timezone || Current.account.local_time_zone)
  end

  def ai_caller?
    Current.user.present? && Current.user.id == Conversation.ai_user_id
  end

  def render_refused(error)
    @refusal = error
    render 'api/v1/accounts/native_appointments/refused', formats: [:json], status: error.status
  end

  def render_invalid_time(error)
    render json: { error: error.message, code: 'time_without_offset' }, status: :unprocessable_entity
  end

  # Yields when the request has no key, or holds it; renders the replay or the 409 otherwise.
  def with_idempotency(action)
    key = request.headers['Idempotency-Key'].presence
    return yield unless key

    redis_key = format(Redis::Alfred::AGENDA_IDEMPOTENCY, account_id: Current.account.id, action: action,
                                                          key: Digest::SHA256.hexdigest(key))
    return replay(redis_key) unless Redis::Alfred.set(redis_key, PENDING, nx: true, ex: IDEMPOTENCY_TTL)

    begin
      appointment = yield
    rescue StandardError
      Redis::Alfred.delete(redis_key)
      raise
    end
    Redis::Alfred.set(redis_key, appointment.id, ex: IDEMPOTENCY_TTL)
  end

  def replay(redis_key)
    stored = Redis::Alfred.get(redis_key)
    raise Agenda::BookingService::Refused.new(:request_in_progress, status: :conflict) if stored.blank? || stored == PENDING

    @appointment = Current.account.appointments.find(stored)
    @idempotent_replay = true
    render 'api/v1/accounts/native_appointments/show', formats: [:json]
  end
end
