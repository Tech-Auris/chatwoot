# `tarefa_em_segundo_plano` (T09, Padrão): a long request becomes a run of
# kind `task` in Sidekiq (VirtualClinic::TaskRunJob), with a bigger budget than
# a conversation. The person may close the screen: the answer lands in this
# chat and a notification says it ended. Capped per account per day.
class VirtualClinic::StartTaskTool < RubyLLM::Tool
  STARTED = 'Tarefa iniciada em segundo plano. Diga em uma frase que a pessoa pode fechar a tela e será avisada quando terminar.'.freeze
  LIMIT = 'A clínica atingiu o limite de tarefas em segundo plano de hoje. Responda aqui mesmo com o que conseguir.'.freeze

  def initialize(thread:, persona:)
    super()
    @thread = thread
    @persona = persona
  end

  def name
    'tarefa_em_segundo_plano'
  end

  def description
    'Faz um pedido longo em segundo plano (análises que pedem muitas consultas). Use quando a pessoa pedir algo ' \
      'grande demais para responder agora. O resultado chega neste chat, com um aviso.'
  end

  def params_schema
    { 'type' => 'object',
      'properties' => { 'pedido' => { 'type' => 'string', 'description' => 'O pedido completo, como você vai executá-lo.' } },
      'required' => %w[pedido] }
  end

  def execute(pedido:)
    return LIMIT if self.class.limit_reached?(@thread.account)

    run = @thread.account.virtual_clinic_routine_runs.create!(
      kind: :task, status: :running, agent_key: @persona.key, user: @thread.user, prompt: pedido.to_s.strip, started_at: Time.current
    )
    VirtualClinic::TaskRunJob.perform_later(run.id)
    STARTED
  end

  def self.limit_reached?(account)
    account.virtual_clinic_routine_runs.task.where(created_at: Time.current.beginning_of_day..).count >= VirtualClinic::Limits.tasks_per_day
  end
end
