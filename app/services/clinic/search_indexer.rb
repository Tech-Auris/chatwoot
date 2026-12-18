# Rebuilds the account's clinic search index from the base layer: builds every entry (titulo, texto,
# refs), upserts the ones that changed, deletes the ones whose record is gone, and embeds the new
# texts in a job. An entry whose text did not change keeps its embedding.
class Clinic::SearchIndexer
  include Clinic::SearchText

  attr_reader :account

  def initialize(account)
    @account = account
  end

  def perform
    built = entries.index_by { |entry| key(entry) }
    existing = account_entries.index_by { |entry| key(entry) }

    ClinicSearchEntry.transaction do
      ClinicSearchEntry.where(id: existing.except(*built.keys).values.map(&:id)).delete_all
      built.each { |entry_key, attributes| save_entry(existing[entry_key], attributes) }
    end
    enqueue_embeddings
    built.size
  end

  def entries
    units.flat_map { |unit| unit_entries(unit) } +
      professionals.flat_map { |professional| Clinic::SearchEntries::ProfessionalEntries.new(professional, links_of(professional)).entries } +
      account.specialties.order(:name).filter_map { |specialty| specialty_entry(specialty) }
  end

  private

  def account_entries
    ClinicSearchEntry.where(account: account).select(:id, :entity_type, :entity_id, :clinic_unit_id, :content_digest).to_a
  end

  def key(entry)
    entry.is_a?(Hash) ? entry.values_at(:entity_type, :entity_id, :clinic_unit_id) : [entry.entity_type, entry.entity_id, entry.clinic_unit_id]
  end

  def save_entry(existing, attributes)
    digest = ClinicSearchEntry.digest(attributes[:titulo], attributes[:texto])
    return if existing&.content_digest == digest

    record = existing ? ClinicSearchEntry.find(existing.id) : ClinicSearchEntry.new(account: account)
    record.update!(attributes.merge(content_digest: digest))
  end

  def enqueue_embeddings
    ClinicSearchEntry.where(account: account).pending_embedding.in_batches(of: Clinic::EmbedSearchEntryJob::BATCH_SIZE) do |batch|
      Clinic::EmbedSearchEntryJob.perform_later(batch.ids)
    end
  end

  def units
    @units ||= account.clinic_units.includes(
      :business_hours, :differentials, :private_payment_methods, { insurers: :plans }, { procedures: { category: :kind } },
      { procedure_categories: %i[kind procedures] }, professional_units: [{ professional: :specialties }, :insurer_rules, :schedules, :prices]
    ).order(:name).to_a
  end

  def professionals
    @professionals ||= account.professionals.includes(:specialties).order(:name).to_a
  end

  def links_of(professional)
    @links_by_professional ||= units.flat_map(&:professional_units).group_by(&:professional_id)
    @links_by_professional.fetch(professional.id, [])
  end

  def unit_entries(unit)
    return [Clinic::SearchEntries::UnitEntry.new(unit).entry] unless unit.active?

    [Clinic::SearchEntries::UnitEntry.new(unit).entry] +
      insurers(unit).map { |insurer| Clinic::SearchEntries::InsurerEntry.new(insurer, unit).entry } +
      unit.procedures.flat_map { |procedure| procedure_entries(procedure, unit) }
  end

  def insurers(unit)
    unit.insurance_acceptance == 'none' ? [] : unit.insurers
  end

  def procedure_entries(procedure, unit)
    performers = unit.professional_units.select do |link|
      link.professional.active? && link.prices.any? { |line| line.active? && line.clinic_procedure_id == procedure.id }
    end
    performers = performers.sort_by { |link| link.professional.name }
    entries = [Clinic::SearchEntries::ProcedureEntry.new(procedure, unit, performers).entry]
    entries << Clinic::SearchEntries::PriceEntry.new(procedure, unit, performers).entry if procedure.active?
    entries.compact
  end

  def person_with_places(professional)
    places = links_of(professional).map(&:clinic_unit).select(&:active?).map(&:name)
    places.any? ? "#{person(professional)} (#{sentence(places)})" : person(professional)
  end

  # The specialty with who practices it and where; skipped when no active professional has it.
  def specialty_entry(specialty)
    names = professionals.select { |professional| professional.active? && professional.specialties.include?(specialty) }
                         .map { |professional| person_with_places(professional) }
    return if names.empty?

    { entity_type: 'especialidade', entity_id: specialty.id, clinic_unit_id: nil, titulo: specialty.name,
      texto: join_lines("Especialidade: #{specialty.name}", field('Profissionais', names)), refs: { specialty_id: specialty.id } }
  end
end
