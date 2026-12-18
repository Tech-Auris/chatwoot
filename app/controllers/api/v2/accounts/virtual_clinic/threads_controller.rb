# The conversation of the current user with one AI teammate.
class Api::V2::Accounts::VirtualClinic::ThreadsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  MESSAGES_SHOWN = 50

  before_action :set_persona
  before_action :authorize_persona

  # Opening the conversation reads it (the Equipe list shows no unread answers).
  def show
    thread = current_thread
    thread.update_columns(last_read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    render_thread(thread)
  end

  # An answer arrived while the conversation was open.
  def read
    current_thread.update_columns(last_read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    head :ok
  end

  def messages
    unless ::VirtualClinic::QuestionLimit.new(account: Current.account, user: Current.user).take
      return render json: { error: 'daily_limit_reached' }, status: :too_many_requests
    end

    thread = current_thread
    question = thread.messages.create!(role: :user, status: :done, content: params.require(:content))
    answer = thread.messages.create!(role: :assistant, status: :pending)
    ::VirtualClinic::AnswerJob.perform_later(answer.id)
    render json: { messages: [question, answer].map(&:push_event_data) }
  end

  # Stop the answer being written (T06): it ends before its next tool call.
  def stop
    answer = current_thread.messages.assistant.pending.find(params.require(:message_id))
    ::VirtualClinic::Stop.request!(answer.id)
    head :ok
  end

  def reset
    render_thread(VirtualClinicThread.create!(account: Current.account, user: Current.user,
                                              **VirtualClinicThread.teammate(Current.account, @persona.key)))
  end

  private

  def set_persona
    @persona = ::VirtualClinic::Persona.find!(params[:persona], account: Current.account)
    raise ActiveRecord::RecordNotFound, "Persona #{@persona.key} is turned off" unless @persona.enabled?
  end

  # The access profile decides who talks to each teammate (`ai_team.<persona>`).
  def authorize_persona
    raise Pundit::NotAuthorizedError unless VirtualClinicPolicy.new(pundit_user, :virtual_clinic).chat_with?(@persona.key)
  end

  def current_thread
    VirtualClinicThread.current_for(account: Current.account, user: Current.user, persona: @persona.key)
  end

  def render_thread(thread)
    render json: { persona: @persona.as_json, thread_id: thread.id,
                   messages: thread.messages.last(MESSAGES_SHOWN).map(&:push_event_data) }
  end
end
