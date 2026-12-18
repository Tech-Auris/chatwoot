# Runs an AI teammate on its own (a routine, a background task or an event)
# as the run's user: their access profile, the teammate's skills and memory.
# The request and the answer go to the user's chat with that teammate, marked
# with the run, and the user is notified when it ends with something to say
# (a silent routine with no news stays quiet, but is kept in the history).
class VirtualClinic::RunExecutor
  def initialize(run, silent: false, budget: VirtualClinic::AnswerService::MAX_TOOL_CALLS)
    @run = run
    @silent = silent
    @budget = budget
    @account = run.account
    @user = run.user
  end

  def perform
    problem = problem()
    return finish(:failed, problem) if problem

    return @run if @run.reload.cancelled?

    answer = start
    VirtualClinic::AnswerService.new(answer, run: @run, silent: @silent, budget: @budget).perform
    answer.reload
    finish(outcome(answer), answer.content, cost: answer.cost_usd)
  end

  private

  def problem
    account_user = @account.account_users.find_by(user: @user)
    return 'Quem criou não faz mais parte da conta.' if account_user.nil?
    return 'Sem acesso a este agente.' unless VirtualClinic::AgentAccess.allows?(@account, account_user, @run.agent_key)
    return 'O assistente de IA (MCP) está desligado.' unless @account.mcp_enabled?

    'A clínica não tem chave da OpenAI.' if VirtualClinicPolicy.openai_api_key(@account).blank?
  end

  def start
    thread = VirtualClinicThread.current_for(account: @account, user: @user, persona: @run.agent_key)
    question = thread.messages.create!(role: :user, status: :done, content: @run.prompt, run_id: @run.id)
    answer = thread.messages.create!(role: :assistant, status: :pending, run_id: @run.id)
    @run.update!(thread_id: thread.id, message_id: answer.id)
    ActionCableBroadcastJob.perform_later([@user.pubsub_token], 'virtual_clinic.message.created', question.push_event_data)
    ActionCableBroadcastJob.perform_later([@user.pubsub_token], 'virtual_clinic.message.created', answer.push_event_data)
    answer
  end

  def outcome(answer)
    return :cancelled if answer.cancelled?
    return :failed if answer.failed?

    @run.reload.details['no_update'] ? :no_update : :done
  end

  def finish(status, result, cost: nil)
    @run.update!(status: status, result: result.to_s.truncate(2000), cost_usd: cost, finished_at: Time.current)
    notify if %i[done failed].include?(status) && @user
    broadcast
    @run
  end

  def notify
    NotificationBuilder.new(notification_type: 'auris_agents_update', user: @user, account: @account, primary_actor: @run).perform
  end

  def broadcast
    return unless @user

    ActionCableBroadcastJob.perform_later([@user.pubsub_token], 'virtual_clinic.run.updated', @run.push_event_data)
  end
end
