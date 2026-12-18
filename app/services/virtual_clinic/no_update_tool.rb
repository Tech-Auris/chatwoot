# `sem_novidade` (T07): offered only to a silent routine. The teammate says
# there is nothing new, the run ends as `no_update` and nobody is notified;
# the run is still in the history.
class VirtualClinic::NoUpdateTool < RubyLLM::Tool
  def initialize(run)
    super()
    @run = run
  end

  def name
    'sem_novidade'
  end

  def description
    'Use quando a rotina não encontrou nada novo nem importante para avisar. Ninguém será notificado. ' \
      'Depois, responda só com uma frase curta dizendo que não houve novidade.'
  end

  def params_schema
    { 'type' => 'object', 'properties' => { 'motivo' => { 'type' => 'string', 'description' => 'Por que não há novidade, em uma frase.' } } }
  end

  def execute(motivo: nil)
    @run.update!(details: @run.details.merge('no_update' => true, 'no_update_reason' => motivo.to_s.truncate(200)))
    'Registrado: sem novidade.'
  end
end
