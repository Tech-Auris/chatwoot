class Api::V1::Accounts::Conversations::MessagesController < Api::V1::Accounts::Conversations::BaseController
  include Events::Types

  before_action :ensure_api_inbox, only: :update

  def index
    @messages = message_finder.perform
  end

  def create
    user = Current.user || @resource
    mb = Messages::MessageBuilder.new(user, @conversation, params)
    @message = mb.perform

    trigger_typing_event(CONVERSATION_TYPING_OFF)
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def update
    Messages::StatusUpdateService.new(message, permitted_params[:status], permitted_params[:external_error]).perform
    @message = message
  end

  def destroy
    authorize message, :destroy?

    # The row lock serializes this with a send still in flight, and the `source_id` is read inside it:
    # either we get there first and the send revokes the message when it persists the `source_id`, or
    # the send got there first and we see the real `source_id` here. Exactly one side revokes.
    reached_provider = false
    message.with_lock do
      message.update!(content: I18n.t('conversations.messages.deleted'), content_type: :text, content_attributes: { deleted: true })
      message.attachments.destroy_all
      reached_provider = message.source_id.present?
    end
    delete_message_on_channel if reached_provider
  end

  def retry
    return if message.blank?
    return head :unprocessable_entity unless reset_message_for_retry

    ::SendReplyJob.perform_later(message.id)
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def translate
    return head :ok if already_translated_content_available?

    translated_content = Integrations::GoogleTranslate::ProcessorService.new(
      message: message,
      target_language: permitted_params[:target_language]
    ).perform

    if translated_content.present?
      translations = {}
      translations[permitted_params[:target_language]] = translated_content
      translations = message.translations.merge!(translations) if message.translations.present?
      message.update!(translations: translations)
    end

    render json: { content: translated_content }
  end

  def edit_content
    new_content = params[:content]
    return render json: { error: 'Content is required' }, status: :unprocessable_entity if new_content.blank?
    return render json: { error: 'Content exceeds maximum length' }, status: :unprocessable_entity if new_content.length > 150_000
    return render json: { error: 'Only outgoing messages can be edited' }, status: :forbidden unless message.outgoing?
    return render json: { error: 'You can only edit your own messages' }, status: :forbidden unless editable_by_current_user?

    original_content = message.content
    write_edit(new_content)

    edit_message_on_channel(new_content, original_content)
    message.announce_edit

    @message = message.reload
  end

  private

  # An agent edits only what they sent; administrators and managers can fix
  # anyone's message (the AI's included).
  def editable_by_current_user?
    return true if Current.account_user&.administrator? || Current.account_user&.manager?

    message.sender.present? && message.sender == Current.user
  end

  def message
    @message ||= @conversation.messages.find(permitted_params[:id])
  end

  def message_finder
    @message_finder ||= MessageFinder.new(@conversation, params)
  end

  def permitted_params
    params.permit(:id, :target_language, :status, :external_error, :content)
  end

  def already_translated_content_available?
    message.translations.present? && message.translations[permitted_params[:target_language]].present?
  end

  def delete_message_on_channel
    return unless @conversation.inbox.channel.respond_to?(:delete_message)

    ::Messages::DeleteOnChannelJob.perform_later(message.id)
  end

  # Shares the lock the DELETE endpoint takes: a delete landing between the `deleted?` check and the
  # `content_attributes` reset would have its flag wiped, and the retry would push the placeholder.
  def reset_message_for_retry
    retryable = false
    message.with_lock do
      next if message.deleted?
      next unless message.failed? && (message.outgoing? || message.template?)

      retryable = true
      Messages::StatusUpdateService.new(message, 'sent').perform
      message.update!(content_attributes: {}, source_id: nil)
    end
    retryable
  end

  # The write is optimistic: the rescue in `edit_message_on_channel` writes the body back when the channel
  # refuses. Automations only hear about the edit once the channel has accepted it.
  def write_edit(new_content)
    # Only save previous_content on first edit to preserve the original message
    previous_content_to_save = message.is_edited ? message.previous_content : message.content
    message.defer_edit_announcement = true
    message.update!(content: new_content, is_edited: true, previous_content: previous_content_to_save)
  end

  def edit_message_on_channel(new_content, original_content)
    return unless @conversation.inbox.channel.respond_to?(:edit_message)
    return if message.source_id.blank?

    @conversation.inbox.channel.edit_message(message, new_content, conversation: @conversation)
  rescue StandardError => e
    Rails.logger.error "Failed to edit message on channel: #{e.message}"
    was_already_edited = message.previous_content != original_content
    if was_already_edited
      message.update!(content: original_content)
    else
      message.update!(content: original_content, is_edited: false, previous_content: nil)
    end
    raise e
  end

  # API inbox check
  def ensure_api_inbox
    # Only API inboxes can update messages
    render json: { error: 'Message status update is only allowed for API inboxes' }, status: :forbidden unless @conversation.inbox.api?
  end

  def trigger_typing_event(event)
    user = Current.user || @resource
    return unless user.is_a?(User)

    Rails.configuration.dispatcher.dispatch(event, Time.zone.now, conversation: @conversation, user: user, is_private: params[:private])
  end
end
