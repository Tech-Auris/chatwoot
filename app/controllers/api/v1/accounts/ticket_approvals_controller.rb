# Turns on or off the manager approval of tickets (account setting
# `ticket_approval_required`), for administrators and managers. It only turns
# on while the account has someone, besides the administrators, who can
# approve: a manager or a member holding `tickets.approve`. Turning it off
# leaves the pending tickets waiting for a decision.
class Api::V1::Accounts::TicketApprovalsController < Api::V1::Accounts::BaseController
  def update
    authorize Current.account, :update_ticket_approval?
    enabled = ActiveModel::Type::Boolean.new.cast(params.require(:enabled))
    if enabled && !approver_besides_administrators?
      return render json: { error: I18n.t('errors.tickets.approval_without_approver') }, status: :unprocessable_entity
    end

    Current.account.update!(ticket_approval_required: enabled)
    @account = Current.account
    render 'api/v1/accounts/show', format: :json
  end

  private

  def approver_besides_administrators?
    Ticket.approvers_for(Current.account).where.not(id: Current.account.administrators.select(:id)).exists?
  end
end
