# One write action offered to the model (T10). It never writes: it checks the
# values, saves a VirtualClinicPendingAction for the person the teammate works
# for and puts its card on the answer. The person approves, edits or refuses
# it there (PendingActionsController).
class VirtualClinic::ProposeActionTool < RubyLLM::Tool
  WAITING = 'Pedido criado. Ele aparece num cartão e só é feito depois que a pessoa aprovar. Diga isso em uma frase.'.freeze

  def initialize(action_key:, answer:, agent_key:, attachments:, run: nil)
    super()
    @action_key = action_key
    @answer = answer
    @agent_key = agent_key
    @attachments = attachments
    @run = run
  end

  def name
    @action_key
  end

  def description
    VirtualClinic::WriteActions.klass(@action_key).description
  end

  def params_schema
    VirtualClinic::WriteActions.klass(@action_key).schema
  end

  def execute(**arguments)
    arguments = arguments.stringify_keys
    problem = VirtualClinic::WriteActions.build(@action_key, account, arguments).problem
    return { error: problem } if problem

    pending = save_pending(arguments)
    @attachments << { 'type' => 'pending_action', 'id' => pending.id }
    WAITING
  end

  private

  def save_pending(arguments)
    params = VirtualClinic::WriteActions.build(@action_key, account, arguments).params
    pending = account.virtual_clinic_pending_actions.create!(
      user: @answer.thread.user, message: @answer, run: @run, agent_key: @agent_key, action_key: @action_key,
      params: params, original_params: params, reason: arguments['motivo'].to_s.truncate(500)
    )
    VirtualClinic::Audit.log(account: account, action: 'action_requested', subject: pending, agent_key: @agent_key,
                             user: @answer.thread.user, details: { action: @action_key, params: params })
    pending
  end

  def account
    @answer.thread.account
  end
end
