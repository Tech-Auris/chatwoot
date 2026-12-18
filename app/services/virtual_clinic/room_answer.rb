# An AI teammate answers a mention in a room (T16), as the person who wrote:
# it sees only what that person's access profile shows. It runs in a child
# thread of the room answer (like a hand-off, so it may ask a teammate once
# and the Stop flag of the room answer reaches it), with the recent talk of
# the room as data, and the result is copied to the room.
class VirtualClinic::RoomAnswer
  CONTEXT = 15
  NO_ACCESS = 'Quem me chamou não pode mais falar comigo.'.freeze

  def initialize(answer, question)
    @answer = answer
    @question = question
    @room = answer.thread
    @account = @room.account
  end

  def perform
    reply = allowed? ? ask : nil
    @answer.update!(status: reply&.status || :failed, content: reply&.content || NO_ACCESS, attachments: reply&.attachments || [],
                    tool_calls: reply&.tool_calls || [], cost_usd: reply&.cost_usd)
    VirtualClinic::RoomBroadcast.new(@room).message(@answer, event: 'virtual_clinic.room.updated')
  end

  private

  def allowed?
    account_user = @account.account_users.find_by(user: @question.author)
    account_user.present? && VirtualClinic::AgentAccess.allows?(@account, account_user, @answer.agent_key)
  end

  def ask
    thread = VirtualClinicThread.create!(account: @account, user: @question.author, parent_message: @answer,
                                         **VirtualClinicThread.teammate(@account, @answer.agent_key))
    thread.messages.create!(role: :user, status: :done, content: prompt)
    reply = thread.messages.create!(role: :assistant, status: :pending)
    VirtualClinic::AnswerService.new(reply, delegated: true).perform
    reply.reload
  end

  def prompt
    recent = @room.messages.done.where(id: ...@question.id).last(CONTEXT).map { |message| "#{speaker(message)}: #{message.content}" }
    "Você está na sala \"#{@room.name}\" da clínica, com pessoas e outros agentes. Conversa recente:\n" \
      "#{VirtualClinic::DataBlock.wrap(recent.join("\n"))}\n\n#{@question.author.available_name} chamou você: #{@question.content}"
  end

  def speaker(message)
    return message.author&.available_name.to_s if message.user?

    VirtualClinic::Persona.find!(message.agent_key, account: @account).name
  rescue ActiveRecord::RecordNotFound
    message.agent_key.to_s
  end
end
