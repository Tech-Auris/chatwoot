# The readiness checks over a set of units: the whole clinic (`identity: true`, which adds the AI
# identity and "Unidades cadastradas") or a single unit. Each item has a 0–1 `pct`, a weight, a
# layer (essential / operational / enrichment, the checklist groups) and the guided setup block it
# opens (`block`, nil = not in the wizard). `detail` carries the counts the screen turns into text.
# Same rules as the Dashboard (lib/completude.ts), mapped to the AurisChat clinic models.
class Clinic::Readiness::Scope
  CAP_WITHOUT_ESSENTIALS = 40
  ITEMS = {
    'identity' => { weight: 1, layer: 'essential', block: nil },
    'units' => { weight: 1, layer: 'essential', block: 'units' },
    'contact' => { weight: 1, layer: 'essential', block: 'units' },
    'business_hours' => { weight: 1, layer: 'essential', block: 'units' },
    'private_care' => { weight: 1, layer: 'operational', block: 'insurers' },
    'procedures' => { weight: 1, layer: 'operational', block: 'procedures' },
    'professionals' => { weight: 1, layer: 'operational', block: 'professionals' },
    'schedules' => { weight: 0.5, layer: 'enrichment', block: 'professionals' },
    'links' => { weight: 1, layer: 'operational', block: 'professionals' },
    'zip_code' => { weight: 0.25, layer: 'enrichment', block: nil },
    'specific_rules' => { weight: 0.5, layer: 'enrichment', block: 'units' }
  }.freeze
  CLINIC_ONLY = %w[identity units].freeze
  # The minimum for the AI to attend (`ok` or not, never a fraction) → the checklist item it opens.
  ESSENTIALS = {
    'identity' => 'identity', 'unit' => 'contact', 'business_hours' => 'business_hours', 'procedure' => 'procedures',
    'professional' => 'professionals'
  }.freeze

  def initialize(units:, professionals:, profile:, agenda_tool:, identity: false)
    @units = units
    @links = links_in_units(professionals)
    @professionals = identity ? professionals : professionals.select { |pro| @links[pro.id].any? }
    @identity_check = Clinic::Readiness::Identity.new(profile)
    @agenda_tool = agenda_tool
    @identity = identity
    @procedures = units.flat_map(&:procedures).select(&:active?)
    @insurers = units.flat_map(&:insurers).select(&:active?)
  end

  def as_json(*)
    items = measured_items
    essentials = essential_items
    raw = raw_score(items)
    locked = essentials.any? { |item| !item[:done] }
    score = locked ? [raw, CAP_WITHOUT_ESSENTIALS].min : raw

    {
      score: score, raw_score: raw, locked: locked, band: band(score, locked),
      pending_count: items.count { |item| !item[:done] },
      items: items.map { |item| item.merge(pct: item[:pct].round(4), percent: (item[:pct] * 100).round) },
      essentials: essentials
    }
  end

  private

  def links_in_units(professionals)
    unit_ids = @units.map(&:id)
    professionals.to_h { |pro| [pro.id, pro.professional_units.select { |link| unit_ids.include?(link.clinic_unit_id) }] }
  end

  def raw_score(items)
    (items.sum { |item| item[:pct] * item[:weight] } / items.sum { |item| item[:weight] } * 100).round
  end

  def band(score, locked)
    return 'red' if locked || score < 50

    score < 80 ? 'yellow' : 'green'
  end

  def measured_items
    ITEMS.filter_map do |key, config|
      next if !@identity && CLINIC_ONLY.include?(key)
      next if key == 'schedules' && @professionals.empty?

      pct, detail = send("#{key}_check")
      { key: key, **config, pct: pct, done: pct >= 1, detail: detail }
    end
  end

  def essential_items
    ESSENTIALS.filter_map do |key, item|
      next if key == 'identity' && !@identity

      { key: key, done: send("#{key}_essential?"), item: key == 'unit' && @units.empty? ? 'units' : item }
    end
  end

  def identity_essential?
    @identity_check.filled?
  end

  def unit_essential?
    @units.any? { |unit| unit.name.present? && address?(unit) && contact?(unit) }
  end

  def business_hours_essential?
    @units.any? { |unit| hours?(unit) }
  end

  def procedure_essential?
    @procedures.any? { |procedure| procedure.name.present? && priced?(procedure) }
  end

  def professional_essential?
    @professionals.any? { |pro| complete_professional?(pro) }
  end

  # Each check returns [pct, detail].
  def identity_check
    [@identity_check.pct, { problems: @identity_check.problems }]
  end

  def units_check
    [@units.any? ? 1.0 : 0.0, {}]
  end

  def contact_check
    pcts = @units.map { |unit| [unit.name.present?, address?(unit), contact?(unit)].count(true) / 3.0 }
    [pcts.empty? ? 0.0 : pcts.sum / pcts.size, {}]
  end

  def business_hours_check
    [ratio(@units.count { |unit| hours?(unit) }, @units.size), {}]
  end

  # The Dashboard's "Particular" insurer with its plans: here the unit's private price tables or payment methods.
  def private_care_check
    done = @units.count { |unit| unit.price_tables.any?(&:active?) || unit.private_payment_methods.any?(&:active?) }
    [ratio(done, @units.size), {}]
  end

  def procedures_check
    missing = @procedures.count { |procedure| !complete_procedure?(procedure) }
    [ratio(@procedures.size - missing, @procedures.size), { total: @procedures.size, missing: missing, requires_duration: @agenda_tool }]
  end

  def professionals_check
    missing = @professionals.count { |pro| !complete_professional?(pro) }
    [ratio(@professionals.size - missing, @professionals.size), { total: @professionals.size, missing: missing }]
  end

  def schedules_check
    missing = @professionals.count { |pro| @links[pro.id].none? { |link| link.schedules.any? } }
    [ratio(@professionals.size - missing, @professionals.size), { missing: missing }]
  end

  # Procedures priced by some professional + insurers some professional takes.
  def links_check
    priced = @professionals.flat_map { |pro| active_prices(pro) }.to_set(&:clinic_procedure_id)
    procedures_missing = @procedures.count { |procedure| priced.exclude?(procedure.id) }
    insurers_missing = @insurers.count do |insurer|
      all_links.none? do |link|
        link.clinic_unit_id == insurer.clinic_unit_id && link.accepts?(insurer)
      end
    end
    total = @procedures.size + @insurers.size
    [ratio(total - procedures_missing - insurers_missing, total), { procedures_missing: procedures_missing, insurers_missing: insurers_missing }]
  end

  def zip_code_check
    [ratio(@units.count { |unit| unit.zip_code.present? }, @units.size), {}]
  end

  def specific_rules_check
    [ratio(@units.count { |unit| unit.specific_rules.compact_blank.any? }, @units.size), {}]
  end

  def address?(unit)
    [unit.street, unit.number, unit.city, unit.state].all?(&:present?)
  end

  def contact?(unit)
    unit.phones.present? || unit.website_url.present? || unit.instagram_url.present?
  end

  def hours?(unit)
    unit.business_hours.any?(&:active?)
  end

  def priced?(procedure)
    procedure.price_state != 'unset'
  end

  def complete_procedure?(procedure)
    procedure.name.present? && priced?(procedure) && (!@agenda_tool || procedure.duration_minutes.to_i.positive?)
  end

  # Name, a specialty, someone who pays (a private price or an insurer taken) and a price line.
  def complete_professional?(pro)
    prices = active_prices(pro)
    pro.name.present? && pro.specialties.any? && prices.any? && payer?(pro, prices)
  end

  def payer?(pro, prices)
    prices.any? { |price| price.clinic_insurer_id.nil? } ||
      @links[pro.id].any? { |link| link.clinic_unit.insurers.any? { |insurer| link.accepts?(insurer) } }
  end

  def active_prices(pro)
    @links[pro.id].flat_map(&:prices).select(&:active?)
  end

  def all_links
    @all_links ||= @professionals.flat_map { |pro| @links[pro.id] }
  end

  def ratio(done, total)
    total.positive? ? [done.to_f / total, 1.0].min : 0.0
  end
end
