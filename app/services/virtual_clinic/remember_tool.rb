# `lembrar`: the AI keeps a useful, lasting fact (about the clinic or how
# this person likes things) for the next conversations, on both plans. Never
# patient data, keys or passwords: the model is told so and
# VirtualClinic::ContentGuard refuses it; refusals go to the audit trail.
class VirtualClinic::RememberTool < RubyLLM::Tool
  def initialize(thread:, agent_key:)
    super()
    @thread = thread
    @agent_key = agent_key
  end

  def name
    'lembrar'
  end

  def description
    'Guarda um fato útil e duradouro para as próximas conversas: algo sobre a clínica (escopo "clinica") ou sobre como esta ' \
      'pessoa prefere as respostas (escopo "pessoal"). Nunca guarde nome, CPF, telefone, e-mail ou dado clínico de paciente, ' \
      'nem chaves ou senhas.'
  end

  def params_schema
    { 'type' => 'object',
      'properties' => { 'texto' => { 'type' => 'string', 'description' => 'O fato, em uma frase curta.' },
                        'escopo' => { 'type' => 'string', 'enum' => %w[clinica pessoal] } },
      'required' => %w[texto escopo] }
  end

  def execute(texto:, escopo: 'clinica')
    memory = VirtualClinicMemory.new(
      account: @thread.account,
      text: texto.to_s.strip, scope: escopo == 'pessoal' ? :user : :clinic, user: @thread.user, created_by: @thread.user,
      origin: :conversation, agent_key: nil
    )
    memory.save ? saved(memory) : refused(memory)
  end

  private

  def saved(memory)
    VirtualClinic::Audit.log(account: @thread.account, user: @thread.user, agent_key: @agent_key, action: 'memory_saved',
                             subject: memory, details: { text: memory.text, scope: memory.scope })
    'Guardado.'
  end

  def refused(memory)
    VirtualClinic::Audit.log(account: @thread.account, user: @thread.user, agent_key: @agent_key, action: 'memory_refused',
                             refused: true, details: { errors: memory.errors.full_messages })
    { error: "Não guardei: #{memory.errors.full_messages.join(' ')}" }
  end
end
