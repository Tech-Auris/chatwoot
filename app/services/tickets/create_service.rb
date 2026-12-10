# Creates a Feedback ticket for an AI/agent message and enqueues the
# asynchronous ClickUp sync. Called by the /api/v1/tickets controller
# (frontend) and by rspec / rails console (backend smoke tests).
#
# Everything remote-side is deferred to a job:
# - `Integrations::Clickup::CreateTaskJob` — writes the ClickUp task,
#   backfills the id / url / status and then uploads the attachments.
# - `Integrations::Clickup::AddCommentJob` (invoked on comment).
#
# This service does not talk to ClickUp itself so the response is not gated
# on the ClickUp API being reachable — the ticket persists locally as
# `pending_sync`, the job retries with backoff, and the operator sees the
# ticket immediately in Meus Tickets regardless.
#
# When the account requires approval (`ticket_approval_required`), a ticket
# opened by someone without `tickets.approve` stays `pending` and is only
# sent once an approver approves it (Ticket#approve!). A ticket opened by an
# approver goes straight away, recorded as approved by them.
class Tickets::CreateService
  def initialize(user:, message:, params:, attachments: [])
    @user = user
    @message = message
    @account = message.account
    @conversation = message.conversation
    @params = params.to_h.with_indifferent_access
    @attachments = attachments
  end

  def perform
    ticket = build_ticket
    if ticket.approval_pending?
      AdministratorNotifications::TicketApprovalMailer.with(account: @account).pending_approval(ticket).deliver_later
      ticket.broadcast_update(notify: true)
    else
      Integrations::Clickup::CreateTaskJob.perform_later(ticket.id)
    end
    ticket
  end

  private

  def build_ticket
    ticket = @account.tickets.new(
      user: @user,
      context: @message,
      conversation: @conversation,
      relatar_problema: @params[:relatar_problema].to_s.strip,
      comportamento_esperado: @params[:comportamento_esperado].to_s.strip,
      sync_status: :pending_sync,
      **approval_attributes
    )
    ticket.attachments.attach(@attachments) if @attachments.present?
    ticket.save!
    ticket
  end

  def approval_attributes
    return { approval_status: :not_required } unless ActiveModel::Type::Boolean.new.cast(@account.ticket_approval_required)
    return { approval_status: :pending } unless approver?

    { approval_status: :approved, approved_by: @user, approval_decided_at: Time.current }
  end

  def approver?
    account_user = @account.account_users.find_by(user: @user)
    FeatureAccess.new(@account).allows?(account_user, 'tickets.approve')
  end
end
