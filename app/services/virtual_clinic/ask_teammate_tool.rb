# Lets one AI teammate hand a question to another (T15): the manager asks
# the secretary about the front desk, Clara asks the clinic's Financeiro
# about a payment. Runs the other one right away, with the same user and
# token (so with that person's access profile, and the receiver's own
# skills: nothing of the asker is inherited), in a child thread of the asking
# answer. Each hand-off is a run (`kind: handoff`) with who asked, who did it
# and the result, shown on the answer. At most HANDOFF_DEPTH hops, never back
# up the chain. The map shows the walk to the teammate's desk meanwhile.
class VirtualClinic::AskTeammateTool < RubyLLM::Tool
  TIMEOUT = 45
  NO_ANSWER = 'Não consegui uma resposta agora. Responda com o que você já tem.'.freeze
  TOO_DEEP = 'Esse repasse passaria do limite de agentes em sequência. Responda com o que você já tem.'.freeze

  # A teammate is only asked when the person in the conversation may talk to it
  # (VirtualClinic::AgentAccess): the answer would reach them anyway.
  def self.allowed?(thread, teammate)
    account_user = thread.account.account_users.find_by(user: thread.user)
    VirtualClinic::AgentAccess.allows?(thread.account, account_user, teammate.key)
  end

  def initialize(answer:, asker:, teammate:, attachments: [])
    super()
    @answer = answer
    @asker = asker
    @teammate = teammate
    @attachments = attachments
  end

  def name
    "perguntar_#{@teammate.key}"
  end

  def description
    "Pergunta algo para #{@teammate.name} (#{@teammate.role}) e devolve a resposta. " \
      "Use para assuntos da área de #{@teammate.name}: #{@teammate.scope}."
  end

  def params_schema
    { 'type' => 'object', 'properties' => { 'pergunta' => { 'type' => 'string', 'description' => 'A pergunta, completa e direta.' } },
      'required' => ['pergunta'] }
  end

  def execute(pergunta:)
    return refuse if @answer.handoff_chain.size >= VirtualClinic::Limits::HANDOFF_DEPTH

    activity('asking')
    VirtualClinic::Activity.new(@answer.handoff_chain.last || @answer)
                           .step!(:asking, VirtualClinic::ActivityLabels::ASKING, agent_key: @asker.key,
                                                                                  label_args: { name: @teammate.name })
    run = hand_off(pergunta)
    run.done? ? run.result : { error: NO_ANSWER }
  ensure
    activity('done')
  end

  private

  def hand_off(question)
    thread = VirtualClinicThread.create!(account: account, user: user, parent_message: @answer,
                                         **VirtualClinicThread.teammate(account, @teammate.key))
    thread.messages.create!(role: :user, status: :done, content: question)
    reply = thread.messages.create!(role: :assistant, status: :pending)
    run = start_run(question, thread, reply)
    reply = ask(reply)
    finish_run(run, reply)
  end

  def ask(reply)
    Timeout.timeout(TIMEOUT) { VirtualClinic::AnswerService.new(reply, delegated: true).perform }
    reply.reload
  rescue Timeout::Error
    reply.update!(status: :failed, content: NO_ANSWER)
    reply
  end

  def start_run(question, thread, reply)
    account.virtual_clinic_routine_runs.create!(kind: :handoff, status: :running, agent_key: @teammate.key, user: user, prompt: question,
                                                requested_by_agent: @asker.key, thread_id: thread.id, message_id: reply.id,
                                                started_at: Time.current)
  end

  def finish_run(run, reply)
    run.update!(status: reply.done? ? :done : :failed, result: reply.content.to_s.truncate(4000), cost_usd: reply.cost_usd,
                finished_at: Time.current)
    @attachments << { 'type' => 'handoff', 'run_id' => run.id, 'from' => @asker.key, 'to' => @teammate.key, 'to_name' => @teammate.name,
                      'status' => run.status }
    run
  end

  def refuse
    VirtualClinic::Audit.log(account: account, action: 'handoff_refused', user: user, agent_key: @asker.key,
                             details: { to: @teammate.key, reason: 'depth' }, refused: true)
    { error: TOO_DEEP }
  end

  def account
    @answer.thread.account
  end

  def user
    @answer.thread.user
  end

  def activity(state)
    ActionCableBroadcastJob.perform_later([user.pubsub_token], 'virtual_clinic.activity',
                                          { persona: @asker.key, target: @teammate.key, state: state, account_id: account.id })
  end
end
