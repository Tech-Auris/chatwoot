# The unit's entry: address, contacts, business hours, scope, infrastructure, payment, insurance
# acceptance and booking policies. A deactivated unit only says it no longer serves.
class Clinic::SearchEntries::UnitEntry
  include Clinic::SearchText

  POLICIES = { rescheduling: 'Reagendamento', cancellation: 'Cancelamento', no_show: 'Falta' }.freeze
  ACCEPTANCE = {
    'all' => 'Aceita todos os convênios.',
    'none' => 'Não aceita convênios: atendimento só particular.'
  }.freeze

  attr_reader :unit

  def initialize(unit)
    @unit = unit
  end

  def entry
    { entity_type: 'unidade', entity_id: unit.id, clinic_unit_id: unit.id, titulo: unit.name, texto: texto,
      refs: { clinic_unit_id: unit.id, integration_code: unit.integration_code, legacy_id: unit.legacy_id }.compact }
  end

  private

  def texto # rubocop:disable Metrics/AbcSize
    return "A unidade #{unit.name} não atende mais." unless unit.active?

    join_lines("Unidade #{unit.name}", field('Endereço', address), field('Referências', unit.references), field('Como chegar', unit.maps_url),
               field('Telefones', phones), field('E-mail', unit.email), field('Site', unit.website_url), field('Instagram', unit.instagram_url),
               bullets('Horário de funcionamento', business_hours), scope, field('Infraestrutura', infrastructure),
               bullets('Diferenciais', unit.differentials.map(&:text)), field('Formas de pagamento no particular', payment_methods),
               insurance, policies)
  end

  def address # rubocop:disable Metrics/AbcSize
    street = [unit.street, unit.number, unit.complement].compact_blank.join(', ')
    city = [unit.city, unit.state].compact_blank.join('/')
    zip = "CEP #{unit.zip_code[0, 5]}-#{unit.zip_code[5, 3]}" if unit.zip_code.present?
    [[street, unit.neighborhood].compact_blank.join(' - '), city, zip].compact_blank.join(', ')
  end

  def phones
    unit.phones.filter_map do |phone|
      next if phone['number'].blank?

      text = [phone['sector'].presence, phone['number']].compact.join(': ')
      phone['responsible'].present? ? "#{text} (#{phone['responsible']})" : text
    end
  end

  def business_hours
    hours = unit.business_hours.to_h do |day|
      text = day.active? ? "#{hour(day.opens_at)} às #{hour(day.closes_at)}" : 'fechado'
      [day.weekday, [day.note.present? ? "#{text} (#{day.note})" : text]]
    end
    week(hours)
  end

  def scope
    not_performed = unit.not_performed if unit.not_performed_state == 'rules'
    [field('Atende', unit.scope_categories + unit.other_scope_items), field('Não realiza', not_performed)]
  end

  def infrastructure
    items = unit.infrastructure.select { |_item, on| on }.keys.filter_map { |item| INFRASTRUCTURE[item] }
    items + unit.other_facilities.filter_map { |item| [item['name'], item['description']].compact_blank.join(': ').presence }
  end

  def payment_methods
    unit.private_payment_methods.select(&:active?).sort_by(&:payment_method).map do |method|
      label = PAYMENT_METHODS[method.payment_method]
      method.notes.present? ? "#{label} (#{method.notes})" : label
    end
  end

  def insurance
    return ACCEPTANCE[unit.insurance_acceptance] if ACCEPTANCE.key?(unit.insurance_acceptance)

    field('Convênios aceitos', unit.insurers.select(&:active?).map(&:name)) if unit.insurance_acceptance == 'listed'
  end

  def policies # rubocop:disable Metrics/AbcSize
    [field('Chegar com antecedência de', minutes(unit.arrival_advance_minutes)),
     field('Tolerância de atraso', minutes(unit.late_tolerance_minutes)),
     field('Antecedência mínima para agendar', minutes(unit.min_booking_notice_minutes)),
     field('Dados pedidos no agendamento', unit.required_booking_fields.map { |item| BOOKING_FIELDS[item] } + unit.custom_booking_fields),
     bullets('Regras importantes', unit.critical_rules + unit.specific_rules),
     POLICIES.map { |key, label| policy(key, label) },
     bullets('Orientações ao paciente', unit.patient_guidance)]
  end

  def policy(key, label)
    case unit.public_send(:"#{key}_policy_state")
    when 'rules' then bullets(label, unit.public_send(:"#{key}_rules"))
    when 'none' then "#{label}: a unidade não tem política de #{label.downcase}."
    end
  end
end
