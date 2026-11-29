# Account-wide appointment lists for n8n. `pending_attendance` tells the hourly
# attendance sweep which ERP bookings already happened and are still open, so
# it asks the ERP only about those and moves the funnel to "Comparecimento
# (ganho)" or "No-Show" from the answer.
class Api::V1::Accounts::AppointmentsController < Api::V1::Accounts::BaseController
  PER_PAGE = 100
  # Bookings older than this are left as they are: the ERP never answered.
  PENDING_WINDOW = 3.days
  # Gives the clinic time to mark the patient before the first check.
  PENDING_GRACE = 30.minutes

  before_action :authorize_appointments

  def pending_attendance
    relation = pending_appointments
    @total = relation.count
    @current_page = [params[:page].to_i, 1].max
    @appointments = relation.includes(conversation: :funnel_stage)
                            .order(:scheduled_for, :id)
                            .offset((@current_page - 1) * PER_PAGE)
                            .limit(PER_PAGE)
  end

  private

  def pending_appointments
    relation = Current.account.appointments.open
                      .where(conversation_id: permitted_conversations.select(:id))
                      .where(scheduled_for: (Time.current - PENDING_WINDOW)..(Time.current - PENDING_GRACE))
                      .where.not(external_id: [nil, ''])
                      .where.not(erp_source_id: nil)
    relation = relation.where(erp_source_id: params[:erp_source_id]) if params[:erp_source_id].present?
    relation
  end

  # Same reach as the funnel: agents only see the conversations of their inboxes.
  def permitted_conversations
    Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
  end

  def authorize_appointments
    authorize :appointment, :"#{action_name}?"
  end
end
