# `esquecer`: the AI deletes one memory it was told is wrong or old (Padrão
# plan only, like deleting on the memory screen). Audited.
class VirtualClinic::ForgetTool < RubyLLM::Tool
  def initialize(thread:, agent_key:)
    super()
    @thread = thread
    @agent_key = agent_key
  end

  def name
    'esquecer'
  end

  def description
    'Apaga uma lembrança pelo número [id] que aparece na sua memória, quando a pessoa disser que ela está errada ou não vale mais.'
  end

  def params_schema
    { 'type' => 'object', 'properties' => { 'id' => { 'type' => 'integer' } }, 'required' => ['id'] }
  end

  def execute(id:)
    memory = VirtualClinicMemory.relevant(account: @thread.account, user: @thread.user, agent_key: @agent_key).find_by(id: id)
    return { error: 'Lembrança não encontrada.' } if memory.nil?

    memory.update!(deleted_at: Time.current)
    VirtualClinic::Audit.log(account: @thread.account, user: @thread.user, agent_key: @agent_key, action: 'memory_deleted',
                             subject: memory, details: { text: memory.text })
    'Apagado.'
  end
end
