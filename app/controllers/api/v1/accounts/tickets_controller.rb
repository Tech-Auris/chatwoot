class Api::V1::Accounts::TicketsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.tickets', only: %i[index show add_comment pending_count update approve reject]
  before_action :fetch_message, only: [:create]
  before_action :fetch_ticket, only: [:show, :add_comment, :update, :approve, :reject]

  # Meus Tickets. The scope narrows via `TicketPolicy::Scope` — an agent
  # sees their own tickets, a manager or admin sees everything in the
  # account with an extra Agente column on the frontend.
  def index
    @tickets = policy_scope(Ticket)
    @pending_approval_count = @tickets.approval_pending.count
    @tickets = @tickets.where(clickup_status_name: status_filter) if status_filter.present?
    @tickets = @tickets.where(approval_status: approval_filter) if approval_filter.present?
    # Meus Tickets has a "Ocultar finalizadas" checkbox that hides every
    # ticket whose ClickUp status collapsed to 'encerrado' (the AurisChat
    # closed state) and every rejected one. Tickets not sent yet (no ClickUp
    # status, e.g. waiting for approval) stay. Applied AFTER the status
    # filter so the two can be combined.
    @tickets = hide_finished(@tickets) if hide_finished?
    @tickets = @tickets.recent_first.page(params[:page])
  end

  # Badge on the Meus Tickets menu: tickets of the account waiting for approval.
  def pending_count
    render json: { pending_approval_count: policy_scope(Ticket).approval_pending.count }
  end

  def show
    authorize @ticket, :show?
  end

  def create
    authorize Ticket, :create?

    @ticket = ::Tickets::CreateService.new(
      user: Current.user,
      message: @message,
      params: ticket_params,
      attachments: Array(params[:attachments]).compact
    ).perform

    render :show, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  # The approver's "Salvar edição": rewrites the texts of a pending ticket.
  # The message and the attachments stay as the author picked them.
  def update
    authorize @ticket, :update?
    @ticket.edit_texts(ticket_params)
    @ticket.save!
    @ticket.broadcast_update(notify: false)
    render :show
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  # Sends the ticket to Auris, with the approver's edits when given.
  def approve
    authorize @ticket, :approve?
    return render_already_decided unless @ticket.approve!(Current.user, ticket_params)

    @ticket.broadcast_update(notify: true)
    render :show
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  # The ticket never reaches Auris; the author sees the reason in Meus Tickets.
  def reject
    authorize @ticket, :reject?
    return render json: { error: I18n.t('errors.tickets.rejection_reason_required') }, status: :unprocessable_entity if params[:reason].blank?
    return render_already_decided unless @ticket.reject!(Current.user, params[:reason])

    @ticket.broadcast_update(notify: true)
    render :show
  end

  def add_comment
    authorize @ticket, :add_comment?
    render json: { error: 'comment is required' }, status: :unprocessable_entity and return if params[:comment].blank?
    render json: { error: 'ticket not synced yet' }, status: :unprocessable_entity and return unless @ticket.sync_synced?

    comment_body = params[:comment].to_s
    ::Integrations::Clickup::AddCommentJob.perform_later(@ticket.id, comment_body, Current.user&.id)
    record_local_update(comment_body)
    @ticket.broadcast_update(notify: false)

    head :accepted
  end

  private

  def fetch_message
    @message = Current.account.messages.find(params[:message_id])
  end

  def fetch_ticket
    @ticket = Current.account.tickets.find(params[:id])
  end

  def ticket_params
    params.permit(:relatar_problema, :comportamento_esperado)
  end

  def status_filter
    params[:status].to_s.strip.presence
  end

  def approval_filter
    params[:approval_status].to_s.strip.presence
  end

  def hide_finished?
    ActiveModel::Type::Boolean.new.cast(params[:hide_finished])
  end

  def hide_finished(tickets)
    tickets.where.not(clickup_status_name: 'encerrado').or(tickets.where(clickup_status_name: nil)).where.not(approval_status: :rejected)
  end

  def render_already_decided
    render json: { error: I18n.t('errors.tickets.already_decided') }, status: :unprocessable_entity
  end

  # Local half of add_comment: append a row to the ticket's Atualização
  # timeline immediately, so the operator sees their comment on the detail
  # modal without waiting for the ClickUp round-trip. `actor_name` is
  # snapshotted here — a later user rename doesn't rewrite history.
  def record_local_update(body)
    actor_name = Current.user&.name.presence || 'Agente'
    @ticket.ticket_updates.create!(user: Current.user, actor_name: actor_name, body: body)
  end
end
