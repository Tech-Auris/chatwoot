class Api::V1::Accounts::ConversationsController < Api::V1::Accounts::BaseController # rubocop:disable Metrics/ClassLength
  include Events::Types
  include DateRangeHelper
  include HmacConcern

  before_action :conversation, except: [:index, :meta, :search, :create, :filter, :presence_subscribe_bulk]
  before_action -> { authorize Conversation, :create? }, only: [:create]
  before_action :inbox, :contact, :contact_inbox, only: [:create]

  ATTACHMENT_RESULTS_PER_PAGE = 100

  def index
    result = conversation_finder.perform
    @conversations = result[:conversations]
    @conversations_count = result[:count]
  end

  def meta
    result = conversation_finder.perform_meta_only
    @conversations_count = result[:count]
  end

  def search
    result = conversation_finder.perform
    @conversations = result[:conversations]
    @conversations_count = result[:count]
  end

  # The contact's conversation in the same inbox created right before this one,
  # shown inside it as "Conversa anterior". Nil when there is none. Also tells
  # this conversation's first message, so the panel offers the previous one
  # only once it has read this conversation back to its start.
  def previous
    @first_message_id = @conversation.messages.minimum(:id)
    @previous_conversation = earlier_in_inbox(@conversation).first
    @has_previous = @previous_conversation.present? && earlier_in_inbox(@previous_conversation).exists?
  end

  def attachments
    @attachments_count = @conversation.attachments.count
    @attachments = @conversation.attachments
                                .includes({ file_attachment: :blob }, message: [:inbox, { sender: { avatar_attachment: :blob } }])
                                .order(created_at: :desc)
                                .page(attachment_params[:page])
                                .per(ATTACHMENT_RESULTS_PER_PAGE)
  end

  def presence_subscribe_bulk
    Conversations::PresenceSubscribeService.new(Current.account, presence_subscribe_params[:conversation_ids]).perform
    head :ok
  end

  def show; end

  def create
    ActiveRecord::Base.transaction do
      @conversation = ConversationBuilder.new(params: params, contact_inbox: @contact_inbox).perform
      Messages::MessageBuilder.new(Current.user, @conversation, params[:message]).perform if params[:message].present?
    end
  end

  def update
    @conversation.update!(permitted_update_params)
    record_campaign_referral if params[:campaign_referral].present?
  end

  def filter
    result = ::Conversations::FilterService.new(params.permit!, current_user, current_account).perform
    @conversations = result[:conversations]
    @conversations_count = result[:count]
  rescue CustomExceptions::CustomFilter::InvalidAttribute,
         CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator,
         CustomExceptions::CustomFilter::InvalidValue => e
    render_could_not_create_error(e.message)
  end

  def mute
    @conversation.mute!
    head :ok
  end

  def unmute
    @conversation.unmute!
    head :ok
  end

  def transcript
    return render(json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden) if contact_pii_restricted?

    render json: { error: 'email param missing' }, status: :unprocessable_entity and return if params[:email].blank?
    return render_payment_required('Email transcript is not available on your plan') unless @conversation.account.email_transcript_enabled?
    return head :too_many_requests unless @conversation.account.within_email_rate_limit?

    ConversationReplyMailer.with(account: @conversation.account).conversation_transcript(@conversation, params[:email])&.deliver_later
    @conversation.account.increment_email_sent_count
    head :ok
  end

  # Downloads the conversation transcript as a PDF file. Grover renders each
  # call in its own Chromium subprocess so concurrent downloads never share
  # state; the service caps how many run at once to avoid OOM (see
  # Conversations::TranscriptPdfService).
  def transcript_pdf
    return render(json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden) if contact_pii_restricted?

    service = Conversations::TranscriptPdfService.new(conversation: @conversation)
    send_data service.perform,
              filename: service.filename,
              type: 'application/pdf',
              disposition: 'attachment'
  rescue Conversations::TranscriptPdfService::OverloadError
    response.headers['Retry-After'] = Conversations::TranscriptPdfService::ACQUIRE_TIMEOUT.to_s
    render json: { error: 'Too many transcript downloads in flight. Please try again in a few seconds.' },
           status: :too_many_requests
  rescue StandardError => e
    # A single bad message or attachment kills the whole PDF, and without the
    # conversation on the log line the operator has no way to find which one.
    Rails.logger.error(
      "TranscriptPdf failed for conversation #{@conversation.display_id} " \
      "(account #{@conversation.account_id}): #{e.class} - #{e.message}"
    )
    ChatwootExceptionTracker.new(e, user: current_user, account: @conversation.account).capture_exception
    render json: { error: 'transcript_pdf_failed' }, status: :internal_server_error
  end

  def toggle_status
    # FIXME: move this logic into a service object
    return toggle_status_if_expected if params.key?(:expected_status)
    return @conversation.bot_handoff! if pending_to_open_by_bot?

    apply_toggle_status
  end

  # A caller that decided from a status it read earlier sends that status as `expected_status`, and the change applies
  # only while the conversation still holds it; otherwise nothing changes and the answer is 409 with the current status.
  # The row lock orders the check and the write against any other write to the conversation, and the handoff event
  # is dispatched only after the lock's transaction commits.
  def toggle_status_if_expected
    unless Conversation.statuses.key?(params[:expected_status])
      return render json: { error: 'expected_status is not a conversation status' }, status: :unprocessable_entity
    end

    handoff = false
    current = @conversation.with_lock do
      next @conversation.status if @conversation.status != params[:expected_status]

      handoff = pending_to_open_by_bot?
      handoff ? @conversation.bot_handoff!(dispatch_event: false) : apply_toggle_status
      nil
    end
    return render json: { error: 'conversation status changed', current_status: current }, status: :conflict if current

    @conversation.dispatch_bot_handoff_event if handoff
  end

  def apply_toggle_status
    if params[:status].present?
      set_conversation_status
      @status = @conversation.save!
    else
      @status = @conversation.toggle_status
    end
    assign_conversation if should_assign_conversation?
  end

  def pending_to_open_by_bot?
    return false unless Current.user.is_a?(AgentBot)

    @conversation.status == 'pending' && params[:status] == 'open'
  end

  def should_assign_conversation?
    @conversation.status == 'open' && Current.user.is_a?(User) && (Current.user&.agent? || Current.user&.manager?)
  end

  def toggle_priority
    @conversation.toggle_priority(params[:priority])
    head :ok
  end

  def toggle_ai_status
    new_state = if params.key?(:ai_enabled)
                  @conversation.set_ai_status!(params[:ai_enabled])
                else
                  @conversation.toggle_ai_status!
                end
    render json: { ai_enabled: new_state }
  end

  def toggle_typing_status
    typing_status_manager = ::Conversations::TypingStatusManager.new(@conversation, Current.user, params)
    typing_status_manager.toggle_typing_status
    head :ok
  end

  def presence_subscribe
    Conversations::PresenceSubscribeService.new(Current.account, [@conversation.display_id]).perform
    head :ok
  end

  def update_last_seen
    # High-traffic accounts generate excessive DB writes when agents frequently switch between conversations.
    # Throttle last_seen updates to once per hour when there are no unread messages to reduce DB load.
    # Always update immediately if there are unread messages to maintain accurate read/unread state.
    # Visiting a conversation should clear any unread inbox notifications for this conversation.
    Notification::MarkConversationReadService.new(user: Current.user, account: Current.account, conversation: @conversation).perform
    @conversation.mentions.unseen.where(user: Current.user).update_all(seen_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    has_unread = assignee? ? @conversation.assignee_unread_messages.any? : @conversation.unread_messages.any?

    # No unread messages - apply throttling to limit DB writes
    return if !has_unread && !should_update_last_seen?

    dispatch_messages_read_event if assignee?

    update_last_seen_on_conversation(DateTime.now.utc, assignee?)
  end

  def unread
    Rails.configuration.dispatcher.dispatch(Events::Types::CONVERSATION_UNREAD, Time.zone.now, conversation: @conversation)

    last_incoming_message = @conversation.messages.incoming.last
    last_seen_at = last_incoming_message.created_at - 1.second if last_incoming_message.present?
    update_last_seen_on_conversation(last_seen_at, true)
  end

  def custom_attributes
    @conversation.custom_attributes = params.permit(custom_attributes: {})[:custom_attributes]
    @conversation.save!
  end

  def destroy
    authorize @conversation, :destroy?
    ::Conversations::DeleteService.new(conversation: @conversation, user: Current.user, ip: request.ip).perform
    head :ok
  end

  private

  # Ad / campaign of a lead that reached an existing conversation from outside
  # the channel (e.g. a website form relayed by n8n). First touch wins.
  def record_campaign_referral
    referral = params.require(:campaign_referral).permit(*::Conversations::CampaignReferralAttributionService::ALLOWED_KEYS)
    ::Conversations::CampaignReferralAttributionService.new(conversation: @conversation, referral: referral.to_h).perform
    @conversation.reload
  end

  def permitted_update_params
    # TODO: Move the other conversation attributes to this method and remove specific endpoints for each attribute
    params.permit(:priority, :summary, :origem)
  end

  def attachment_params
    params.permit(:page)
  end

  def presence_subscribe_params
    params.permit(conversation_ids: [])
  end

  def update_last_seen_on_conversation(last_seen_at, update_assignee)
    updates = { agent_last_seen_at: last_seen_at }
    updates[:assignee_last_seen_at] = last_seen_at if update_assignee.present?

    # rubocop:disable Rails/SkipsModelValidations
    @conversation.update_columns(updates)
    # rubocop:enable Rails/SkipsModelValidations
  end

  def unseen_activity?
    @conversation.last_activity_at.present? &&
      (@conversation.agent_last_seen_at.blank? || @conversation.last_activity_at > @conversation.agent_last_seen_at)
  end

  def should_update_last_seen?
    # Always update when there's unseen activity (e.g. soft-disabled group conversations that don't create messages)
    return true if unseen_activity?

    # Update if at least one relevant timestamp is older than 1 hour or not set
    # This prevents redundant DB writes when agents repeatedly view the same conversation
    agent_needs_update = @conversation.agent_last_seen_at.blank? || @conversation.agent_last_seen_at < 1.hour.ago
    return agent_needs_update unless assignee?

    # For assignees, check both timestamps - update if either is old
    assignee_needs_update = @conversation.assignee_last_seen_at.blank? || @conversation.assignee_last_seen_at < 1.hour.ago
    agent_needs_update || assignee_needs_update
  end

  def set_conversation_status
    @conversation.status = params[:status]
    @conversation.snoozed_until = parse_date_time(params[:snoozed_until].to_s) if params[:snoozed_until]
  end

  def assign_conversation
    @conversation.assignee = current_user
    @conversation.save!
  end

  def conversation
    @conversation ||= Current.account.conversations.find_by!(display_id: params[:id])
    authorize @conversation, :show?
  end

  def earlier_in_inbox(conversation)
    scope = Current.account.conversations.where(contact_id: conversation.contact_id, inbox_id: conversation.inbox_id)
                   .where('(conversations.created_at, conversations.id) < (?, ?)', conversation.created_at, conversation.id)
    Conversations::PermissionFilterService.new(scope, Current.user, Current.account).perform
                                          .reorder(created_at: :desc, id: :desc)
  end

  def inbox
    return if params[:inbox_id].blank?

    @inbox = Current.account.inboxes.find(params[:inbox_id])
    authorize @inbox, :show?
  end

  def contact
    return if params[:contact_id].blank?

    @contact = Current.account.contacts.find(params[:contact_id])
  end

  def contact_inbox
    @contact_inbox = build_contact_inbox

    # fallback for the old case where we do look up only using source id
    # In future we need to change this and make sure we do look up on combination of inbox_id and source_id
    # and deprecate the support of passing only source_id as the param
    lookup_scope = @inbox ? @inbox.contact_inboxes : ContactInbox.joins(:inbox).where(inboxes: { account_id: Current.account.id })
    @contact_inbox ||= lookup_scope.find_by!(source_id: params[:source_id])
    authorize @contact_inbox.inbox, :show?
  rescue ActiveRecord::RecordNotUnique
    render json: { error: 'source_id should be unique' }, status: :unprocessable_entity
  end

  def build_contact_inbox
    return if @inbox.blank? || @contact.blank?

    ContactInboxBuilder.new(
      contact: @contact,
      inbox: @inbox,
      source_id: params[:source_id],
      hmac_verified: hmac_verified?
    ).perform
  end

  def conversation_finder
    @conversation_finder ||= ConversationFinder.new(Current.user, params)
  end

  def assignee?
    @conversation.assignee_id? && Current.user == @conversation.assignee
  end

  def dispatch_messages_read_event
    # NOTE: Use old `agent_last_seen_at`, so we reference messages received after that
    Rails.configuration.dispatcher.dispatch(Events::Types::MESSAGES_READ, Time.zone.now, conversation: @conversation,
                                                                                         last_seen_at: @conversation.agent_last_seen_at)
  end
end

Api::V1::Accounts::ConversationsController.prepend_mod_with('Api::V1::Accounts::ConversationsController')
