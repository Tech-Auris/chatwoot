# Blocked periods of the native Agenda (ScheduleBlock): a professional's (vacation, meeting) or a
# whole unit's (holiday, without `professional_id`). Times as ISO 8601 with the offset. Reading is
# open to every member; blocking and unblocking need the Padrão plan (NativeAppointmentPolicy).
# A professional login blocks and unblocks only their own time.
class Api::V1::Accounts::ScheduleBlocksController < Api::V1::Accounts::BaseController
  include NativeAgenda

  MAX_DAYS = 31

  allow_professional :create, :destroy
  before_action -> { @block = Current.account.schedule_blocks.find(params[:id]) }, only: :destroy
  before_action -> { authorize_native(@block || ScheduleBlock, :"#{action_name}?") }

  def index
    from = Agenda::TimeParam.parse!(params[:from], 'from')
    to = Agenda::TimeParam.parse!(params[:to], 'to')
    blocks = Current.account.schedule_blocks.overlapping(from, to).includes(:professional, :clinic_unit).order(:starts_at)
    blocks = blocks.where(clinic_unit_id: params[:clinic_unit_id]) if params[:clinic_unit_id].present?
    render json: { payload: blocks.map { |block| block_json(block) } }
  end

  def create
    block = Current.account.schedule_blocks.create!(
      clinic_unit: Current.account.clinic_units.find(params[:clinic_unit_id]), professional: professional,
      starts_at: Agenda::TimeParam.parse!(params[:starts_at], 'starts_at'), ends_at: Agenda::TimeParam.parse!(params[:ends_at], 'ends_at'),
      reason: params[:reason], created_by: Current.user
    )
    render json: { payload: block_json(block) }
  end

  def destroy
    @block.destroy!
    head :ok
  end

  private

  def professional
    return current_professional if Current.account_user&.professional?

    Current.account.professionals.find(params[:professional_id]) if params[:professional_id].present?
  end

  def block_json(block)
    zone = Time.find_zone(block.clinic_unit.timezone)
    {
      id: block.id, clinic_unit_id: block.clinic_unit_id, clinic_unit_name: block.clinic_unit.name,
      professional_id: block.professional_id, professional_name: block.professional&.name, reason: block.reason,
      starts_at: block.starts_at.in_time_zone(zone).iso8601, ends_at: block.ends_at.in_time_zone(zone).iso8601
    }
  end
end
