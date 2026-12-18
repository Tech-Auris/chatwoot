# The procedure's entry in its unit: category, duration, description, notes and patient guidance
# (the procedure knowledge, story 17th71zcpan item 4) and who performs it. Prices have their own entry.
class Clinic::SearchEntries::ProcedureEntry
  include Clinic::SearchText

  attr_reader :procedure, :unit, :performers

  def initialize(procedure, unit, performers)
    @procedure = procedure
    @unit = unit
    @performers = performers
  end

  def entry
    { entity_type: 'procedimento', entity_id: procedure.id, clinic_unit_id: unit.id, titulo: procedure.name, texto: texto,
      refs: { procedure_id: procedure.id, clinic_unit_id: unit.id, integration_code: procedure.integration_code, tuss_code: procedure.tuss_code,
              legacy_id: procedure.legacy_id }.compact }
  end

  private

  def texto # rubocop:disable Metrics/AbcSize
    return "A unidade #{unit.name} não realiza mais o procedimento #{procedure.name}." unless procedure.active?

    join_lines("#{procedure.name}, na unidade #{unit.name}", field('Categoria', category), field('Duração', minutes(procedure.duration_minutes)),
               field('Descrição', procedure.description), field('Observações', procedure.notes),
               field('Orientações ao paciente', procedure.patient_guidance), field('Realizado por', performer_names),
               ('Precisa ser agendado com um profissional específico.' if procedure.requires_specific_professional?),
               ('O agendamento é feito pela equipe, não pela IA.' unless procedure.ai_bookable?))
  end

  def performer_names
    performers.map { |link| person(link.professional) }
  end

  def category
    procedure.category.display_name if procedure.category&.active?
  end
end
