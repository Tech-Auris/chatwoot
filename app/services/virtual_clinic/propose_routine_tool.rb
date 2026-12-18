# `criar_rotina`: the AI only proposes a routine. The proposal goes in a card
# on the answer (agent, when and what it does) and the routine is saved only
# when the person confirms it there (RoutinesController#create). Padrão plan.
class VirtualClinic::ProposeRoutineTool < RubyLLM::Tool
  KINDS = { 'uma_vez' => 'once', 'diaria' => 'daily', 'semanal' => 'weekly', 'mensal' => 'monthly' }.freeze
  READY = 'Proposta pronta: ela aparece num cartão e só vale depois que a pessoa confirmar. Diga isso em uma frase, sem repetir os detalhes.'.freeze

  def initialize(thread:, persona:, attachments:)
    super()
    @thread = thread
    @persona = persona
    @attachments = attachments
  end

  def name
    'criar_rotina'
  end

  def description
    'Propõe uma rotina: algo que você vai fazer sozinho no horário combinado (uma vez, todo dia, toda semana ou todo mês) ' \
      'ou quando algo acontecer (evento), e entregar aqui no chat. Use quando a pessoa pedir um lembrete ou algo recorrente. ' \
      'A rotina só é criada depois que a pessoa confirmar no cartão.'
  end

  def params_schema
    { 'type' => 'object',
      'properties' => {
        'o_que_fazer' => { 'type' => 'string', 'description' => 'O pedido que você vai executar a cada vez, completo.' },
        'tipo' => { 'type' => 'string', 'enum' => KINDS.keys },
        'horario' => { 'type' => 'string', 'description' => 'HH:MM, no horário da clínica.' },
        'dias_semana' => { 'type' => 'array', 'items' => { 'type' => 'integer' }, 'description' => '1 = segunda … 7 = domingo.' },
        'dia_mes' => { 'type' => 'integer' },
        'data' => { 'type' => 'string', 'description' => 'AAAA-MM-DD, para uma vez só.' },
        'evento' => { 'type' => 'string', 'enum' => VirtualClinicRoutine::EVENTS,
                      'description' => 'Em vez de horário: rodar quando isto acontecer.' },
        'silenciosa' => { 'type' => 'boolean', 'description' => 'Só avisar quando houver novidade.' }
      },
      'required' => %w[o_que_fazer] }
  end

  def execute(o_que_fazer:, **options)
    routine = build(o_que_fazer, options.stringify_keys)
    return { error: routine.errors.full_messages.join(' ') } unless routine.valid?

    @attachments << proposal(routine)
    READY
  end

  private

  def build(prompt, options)
    event = options['evento'].presence
    VirtualClinicRoutine.new(
      account: @thread.account, owner: @thread.user, agent_key: @persona.key, prompt: prompt.to_s.strip,
      trigger_type: event ? :event : :schedule, event_key: event, silent: options['silenciosa'] == true,
      schedule: if event
                  {}
                else
                  { 'kind' => KINDS[options['tipo']], 'time' => options['horario'], 'weekdays' => options['dias_semana'],
                    'day' => options['dia_mes'], 'date' => options['data'] }.compact
                end
    )
  end

  def proposal(routine)
    { 'type' => 'routine_proposal', 'agent_key' => routine.agent_key, 'agent_name' => @persona.name, 'prompt' => routine.prompt,
      'trigger_type' => routine.trigger_type, 'schedule' => routine.schedule, 'event_key' => routine.event_key,
      'silent' => routine.silent, 'next_run_at' => routine.next_run_at&.to_i,
      'description' => VirtualClinic::Schedule.new(routine.schedule, routine.time_zone).describe(event_key: routine.event_key) }
  end
end
