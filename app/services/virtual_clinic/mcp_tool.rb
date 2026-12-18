# One MCP Auris tool exposed to RubyLLM. The account comes from the session and
# is forced on every call: it is hidden from the model, and a call naming
# another account is refused. Each call goes through VirtualClinic::ToolPolicy,
# the account's per-minute limit and the answer's budget, and what comes back
# is wrapped as data (VirtualClinic::DataBlock).
class VirtualClinic::McpTool < RubyLLM::Tool
  BUDGET_SPENT = 'Limite de consultas desta resposta atingido. Responda com o que você já tem.'.freeze
  RATE_LIMITED = 'Limite de consultas por minuto da clínica atingido. Responda com o que você já tem.'.freeze
  REFUSED = 'Consulta recusada pelas regras da Auris.'.freeze

  def initialize(client:, account_id:, definition:, budget:, policy: nil)
    super()
    @client = client
    @account_id = account_id
    @definition = definition
    @budget = budget
    @policy = policy
  end

  def name
    @definition['name']
  end

  def description
    @definition['description']
  end

  def params_schema
    schema = @definition['inputSchema'].deep_dup.except('$schema')
    schema['properties']&.delete('account_id')
    schema['required']&.delete('account_id')
    schema
  end

  def execute(**arguments)
    refusal = refusal(arguments)
    return { error: refusal } if refusal
    return { error: BUDGET_SPENT } unless @budget.spend

    result = @client.call(name, arguments.except(:account_id).merge(account_id: @account_id))
    result.is_a?(Hash) ? result : VirtualClinic::DataBlock.wrap(result)
  end

  private

  def refusal(arguments)
    return if @policy.nil?

    other_account = arguments[:account_id].presence && arguments[:account_id].to_s != @account_id.to_s
    @policy.refuse!(name, 'other_account', account_id: arguments[:account_id]) if other_account
    @policy.check!(name)
    @policy.refuse!(name, 'rate_limit') unless VirtualClinic::ToolRateLimit.take(account)
    nil
  rescue VirtualClinic::ToolPolicy::Refused => e
    e.message == 'rate_limit' ? RATE_LIMITED : REFUSED
  end

  def account
    @account ||= Account.find(@account_id)
  end
end
