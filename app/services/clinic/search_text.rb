# Readable pt-BR pieces for the clinic search texts. The texts are what the secretary AI reads (the
# contract of story 17th71zcpan), so they are always pt-BR, never IDs, scores, numeric weekdays or
# empty labels: a blank value yields no line.
module Clinic::SearchText
  WEEKDAY_ORDER = [1, 2, 3, 4, 5, 6, 0].freeze
  WEEKDAYS = { 0 => 'Domingo', 1 => 'Segunda', 2 => 'Terça', 3 => 'Quarta', 4 => 'Quinta', 5 => 'Sexta', 6 => 'Sábado' }.freeze
  PREFIXES = { 'dr' => 'Dr.', 'dra' => 'Dra.', 'prof' => 'Prof.' }.freeze
  INFRASTRUCTURE = {
    'free_parking' => 'Estacionamento gratuito', 'paid_parking' => 'Estacionamento pago', 'accessibility' => 'Acessibilidade',
    'waiting_room' => 'Sala de espera', 'wifi' => 'Wi-Fi', 'breakfast' => 'Café da manhã', 'kids_area' => 'Área kids',
    'usb_chargers' => 'Carregadores USB', 'pet_friendly' => 'Pet friendly'
  }.freeze
  PAYMENT_METHODS = { 'pix' => 'PIX', 'card' => 'Cartão', 'card_installments' => 'Cartão parcelado', 'cash' => 'Dinheiro' }.freeze
  BOOKING_FIELDS = {
    'full_name' => 'Nome completo', 'cpf' => 'CPF', 'birth_date' => 'Data de nascimento', 'zip_code' => 'CEP', 'email' => 'E-mail',
    'rg' => 'RG', 'insurance_card' => 'Cartão do convênio', 'address' => 'Endereço'
  }.freeze
  PRICE_STATES = {
    'on_request' => 'sob consulta', 'free' => 'gratuito', 'covered' => 'coberto pelo convênio, sem custo para o paciente',
    'not_covered' => 'não coberto'
  }.freeze

  module_function

  def join_lines(*items)
    items.flatten.compact_blank.join("\n")
  end

  def field(label, value)
    value = Array(value).compact_blank.join(', ') if value.is_a?(Array)
    "#{label}: #{value}" if value.present?
  end

  def bullets(label, items)
    items = Array(items).compact_blank
    return if items.empty?

    "#{label}:\n#{items.map { |item| "- #{item}" }.join("\n")}"
  end

  # ['a', 'b', 'c'] → "a, b e c".
  def sentence(items)
    items.size <= 1 ? items.first.to_s : "#{items[0..-2].join(', ')} e #{items.last}"
  end

  def hour(time)
    time.strftime('%H:%M')
  end

  # { weekday => ['08:00 às 12:00', …] } → "Segunda: 08:00 às 12:00, 14:00 às 18:00", Monday first.
  def week(intervals)
    WEEKDAY_ORDER.filter_map { |day| "#{WEEKDAYS[day]}: #{intervals[day].join(', ')}" if intervals[day].present? }
  end

  def minutes(value)
    return if value.nil?
    return "#{value} minutos" if value < 60 || (value % 60).nonzero?

    hours = value / 60
    hours == 1 ? '1 hora' : "#{hours} horas"
  end

  def money(cents)
    whole, decimals = format('%.2f', cents / 100.0).split('.')
    "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
  end

  # A price state as the clinic wrote it; nil when not answered (`unset`).
  def price(state, cents, notes = nil)
    text = case state
           when 'amount' then money(cents)
           when 'copay' then "coparticipação de #{money(cents)}"
           else PRICE_STATES[state]
           end
    return if text.nil?

    notes.present? ? "#{text} (#{notes})" : text
  end

  def person(professional)
    [PREFIXES[professional.prefix], professional.name].compact.join(' ')
  end

  # Which plans of the insurer the unit takes: all, all but the excluded ones, or the listed ones.
  def plans(insurer)
    active = insurer.plans.select(&:active?)
    return listed_plans(active) if insurer.plans_scope == 'listed'

    excluded = active.select(&:excluded?).map { |plan| "#{plan.name} (#{plan.exclusion_reason})" }
    excluded.empty? ? 'todos os planos' : "todos os planos, exceto #{sentence(excluded)}"
  end

  def listed_plans(active)
    names = active.reject(&:excluded?).map(&:name)
    "somente os planos #{sentence(names)}" if names.any?
  end

  # "Unimed (todos os planos, exceto Básico (rede restrita))".
  def with_plans(insurer)
    text = plans(insurer)
    text ? "#{insurer.name} (#{text})" : insurer.name
  end

  # Texts per professional ([[name, text]]) → one text when all agree, else "com Dr. X: …; com os demais: …".
  # The largest group, when it has more than one professional, becomes "os demais".
  def by_professional(pairs)
    groups = professional_groups(pairs)
    return groups.first&.first if groups.size <= 1

    rest_text, rest_names = groups.first
    return groups.map { |text, names| "com #{sentence(names)}: #{text}" }.join('; ') if rest_names.size == 1

    [*groups.drop(1).map { |text, names| "com #{sentence(names)}: #{text}" }, "com os demais: #{rest_text}"].join('; ')
  end

  # [[text, [names]]], largest group first, ties in the professionals' order.
  def professional_groups(pairs)
    groups = pairs.select(&:last).group_by(&:last).map { |text, items| [text, items.map(&:first)] }
    groups.sort_by.with_index { |(_text, names), index| [-names.size, index] }
  end
end
