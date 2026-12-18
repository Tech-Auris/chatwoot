# Rooms of Auris Agents (T16, Padrão): channels with people and AI teammates.
# A person sees only the rooms they are in (and needs `module.virtual_clinic`
# in their access profile); administrators and managers create and remove
# them. An AI teammate answers only when mentioned (VirtualClinic::RoomPost).
class Api::V2::Accounts::VirtualClinic::RoomsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'
  MESSAGES_SHOWN = 50

  before_action { authorize :virtual_clinic, :show? }
  before_action { require_plan!('rooms') }
  before_action(only: %i[create destroy]) { authorize :virtual_clinic, :ai_team_manager? }
  before_action :set_room, only: %i[show messages destroy]

  def index
    render json: { rooms: rooms.order(:name).map { |room| room_json(room) } }
  end

  def show
    render json: room_json(@room).merge(messages: @room.messages.last(MESSAGES_SHOWN).map(&:push_event_data))
  end

  def create
    room = VirtualClinicThread.transaction { build_room }
    ::VirtualClinic::Audit.log(account: Current.account, action: 'room_created', subject: room, user: Current.user,
                               details: { users: member_user_ids, agents: member_agent_keys })
    render json: room_json(room)
  end

  def messages
    message = ::VirtualClinic::RoomPost.new(@room, Current.user, params.require(:content)).perform
    render json: message.push_event_data
  end

  def destroy
    @room.destroy!
    ::VirtualClinic::Audit.log(account: Current.account, action: 'room_deleted', subject: @room, user: Current.user)
    head :ok
  end

  private

  def build_room
    room = VirtualClinicThread.create!(account: Current.account, user: Current.user, kind: :room, name: params.require(:name).to_s.strip)
    (member_user_ids + [Current.user.id]).uniq.each { |id| room.room_members.create!(user_id: id) }
    member_agent_keys.each { |key| room.room_members.create!(agent_key: key) }
    room
  end

  def rooms
    VirtualClinicThread.where(account: Current.account).rooms_of(Current.user)
  end

  def set_room
    @room = rooms.find(params[:id])
  end

  def member_user_ids
    Current.account.users.where(id: Array(params[:user_ids])).pluck(:id)
  end

  def member_agent_keys
    keys = ::VirtualClinic::Persona.all(account: Current.account).select(&:enabled?).map(&:key)
    Array(params[:agent_keys]).map(&:to_s) & keys
  end

  def room_json(room)
    members = room.room_members.includes(:user)
    { id: room.id, name: room.name, created_by: room.user_id,
      people: members.select(&:user_id).map { |member| { id: member.user_id, name: member.user.available_name } },
      agents: members.select(&:agent_key).map(&:agent_key) }
  end
end
