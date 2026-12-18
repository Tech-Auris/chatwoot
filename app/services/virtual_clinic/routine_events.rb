# Event routines (T08): something happened in the clinic (an appointment was
# cancelled, a patient missed it, a message failed to send…) and the routines
# waiting for it run. Equal events within WINDOW become one grouped run: the
# first one schedules VirtualClinic::RoutineEventJob, the others only add up.
# Only ids go along, never patient data.
module VirtualClinic::RoutineEvents
  WINDOW = 5.minutes
  MAX_IDS = 20

  module_function

  def publish(account, event_key, subject_id: nil)
    return unless listening?(account, event_key)

    count = Redis::Alfred.incr(count_key(account, event_key))
    Redis::Alfred.expire(count_key(account, event_key), WINDOW * 2)
    remember(account, event_key, subject_id)
    VirtualClinic::RoutineEventJob.set(wait: WINDOW).perform_later(account.id, event_key) if count == 1
  end

  # What gathered in the window, emptied for the next one: `{ count:, ids: }`.
  def take(account, event_key)
    count, ids = Redis::Alfred.with do |redis|
      redis.multi do |transaction|
        transaction.get(count_key(account, event_key))
        transaction.lrange(ids_key(account, event_key), 0, -1)
        transaction.del(count_key(account, event_key), ids_key(account, event_key))
      end
    end
    { count: count.to_i, ids: ids.uniq }
  end

  def listening?(account, event_key)
    VirtualClinicRoutine::EVENTS.include?(event_key) &&
      account.virtual_clinic_routines.active.on_event.exists?(event_key: event_key) &&
      VirtualClinic::Plan.allows?(account, 'routines')
  end

  def remember(account, event_key, subject_id)
    return if subject_id.blank?

    Redis::Alfred.with do |redis|
      redis.lpush(ids_key(account, event_key), subject_id.to_s)
      redis.ltrim(ids_key(account, event_key), 0, MAX_IDS - 1)
      redis.expire(ids_key(account, event_key), (WINDOW * 2).to_i)
    end
  end

  def count_key(account, event_key)
    "virtual_clinic:event:#{account.id}:#{event_key}:count"
  end

  def ids_key(account, event_key)
    "virtual_clinic:event:#{account.id}:#{event_key}:ids"
  end
end
