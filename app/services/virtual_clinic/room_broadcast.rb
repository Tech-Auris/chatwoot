# Sends a room message to every person in the room, live (T16).
class VirtualClinic::RoomBroadcast
  def initialize(room)
    @room = room
  end

  def message(message, event: 'virtual_clinic.room.message')
    tokens = User.where(id: @room.room_members.where.not(user_id: nil).select(:user_id)).pluck(:pubsub_token)
    ActionCableBroadcastJob.perform_later(tokens, event, message.push_event_data) if tokens.any?
  end
end
