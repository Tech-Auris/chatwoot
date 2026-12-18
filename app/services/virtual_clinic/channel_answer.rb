# An AI teammate answers a mention in an internal chat channel (T16), as the
# person who wrote: it sees only what that person's access profile shows. It
# works in a hidden conversation (`kind: channel`) with the recent talk of the
# channel as data, and the answer goes to the channel (or to the thread the
# mention came from) as a message of the teammate, live for every member.
# While it works, the members see it typing.
class VirtualClinic::ChannelAnswer
  include Events::Types

  CONTEXT = 15
  NO_ACCESS = 'Seu perfil de acesso não permite falar comigo. Fale com o administrador da clínica.'.freeze
  MENTION_LINK = %r{\[([^\]]+)\]\(mention://[^)]+\)}

  def initialize(question, agent)
    @question = question
    @agent = agent
    @channel = question.channel
    @account = question.account
  end

  def perform
    return unless answerable?

    typing(INTERNAL_CHAT_TYPING_ON)
    post(allowed? ? ask : NO_ACCESS)
  ensure
    typing(INTERNAL_CHAT_TYPING_OFF) if @typing
  end

  private

  # Still true when the job runs: the teammate is on and in the channel, and the plan allows it.
  def answerable?
    @question.sender.present? && @account.virtual_clinic_enabled? && VirtualClinic::Plan.allows?(@account, 'channel_agents') &&
      @channel.channel_agents.exists?(virtual_clinic_agent_id: @agent.id) &&
      VirtualClinic::Persona.find!(@agent.key, account: @account).enabled?
  rescue ActiveRecord::RecordNotFound
    false
  end

  def allowed?
    account_user = @account.account_users.find_by(user: @question.sender)
    VirtualClinic::AgentAccess.allows?(@account, account_user, @agent.key) &&
      InternalChat::ChannelPolicy.new({ user: @question.sender, account: @account, account_user: account_user }, @channel).show?
  end

  def ask
    thread = VirtualClinicThread.create!(account: @account, user: @question.sender, kind: :channel,
                                         **VirtualClinicThread.teammate(@account, @agent.key))
    thread.messages.create!(role: :user, status: :done, content: prompt)
    reply = thread.messages.create!(role: :assistant, status: :pending)
    VirtualClinic::AnswerService.new(reply, delegated: true).perform
    reply.reload.content.presence || VirtualClinic::AnswerService::EMPTY_ANSWER
  end

  def prompt
    "Você está no canal \"#{@channel.name}\" do chat interno da clínica, com pessoas e outros agentes. Conversa recente:\n" \
      "#{VirtualClinic::DataBlock.wrap(recent.map { |message| "#{speaker(message)}: #{plain(message.content)}" }.join("\n"))}\n\n" \
      "#{@question.sender.available_name} chamou você: #{plain(@question.content)}"
  end

  # The talk before the mention: the thread it came from, or the channel.
  def recent
    scope = @channel.messages.text.where(id: ...@question.id).includes(:sender, :sender_agent)
    scope = @question.parent_id ? scope.where(id: @question.parent_id).or(scope.where(parent_id: @question.parent_id)) : scope.where(parent_id: nil)
    scope.order(:id).last(CONTEXT)
  end

  def speaker(message)
    message.sender_data&.dig(:name).to_s
  end

  def plain(text)
    text.to_s.gsub(MENTION_LINK, '\1')
  end

  def post(content)
    message = @channel.messages.create!(account: @account, sender_agent: @agent, content: content, parent_id: @question.parent_id)
    Rails.configuration.dispatcher.dispatch(INTERNAL_CHAT_MESSAGE_CREATED, Time.zone.now, message: message)
  end

  def typing(event)
    @typing = true
    Rails.configuration.dispatcher.dispatch(event, Time.zone.now, channel: @channel, agent_sender: @agent.chat_sender_data)
  end
end
