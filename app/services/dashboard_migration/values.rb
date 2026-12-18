# Conversions from the Dashboard's values to the Rails cadastro (story 17th71z9k5a, 07/12 rules):
# a blank is "não informado", never an answer; 9.999.999 or preco_sob_consulta is "sob consulta";
# 0 is "gratuito" in private and "coberto pelo convênio" with an insurer.
module DashboardMigration::Values
  ON_REQUEST_SENTINEL = 9_999_999
  PREFIX = /\A(dra|dr|prof)\.?\s+/i
  COUNCIL = %r{\b(CRM|CRO|CRP|CRN|CRFa|CREFITO|COREN|CRBM|CRF)\s*[-/:]?\s*(?:([A-Z]{2})\s*[-/:]?\s*)?
              (?:n[º°o.]*\s*)?(\d{2,7})(?:\s*[-/]?\s*([A-Z]{2})\b)?}ix
  PAYMENT_METHODS = {
    'pix' => 'pix', 'dinheiro' => 'cash', 'especie' => 'cash',
    'parcel' => 'card_installments', 'cartao' => 'card', 'credito' => 'card', 'debito' => 'card'
  }.freeze
  INFRASTRUCTURE = {
    'estacionamento gratuito' => 'free_parking', 'estacionamento pago' => 'paid_parking', 'acessib' => 'accessibility',
    'sala de espera' => 'waiting_room', 'wi-fi' => 'wifi', 'wifi' => 'wifi', 'cafe' => 'breakfast', 'kids' => 'kids_area',
    'brinquedoteca' => 'kids_area', 'usb' => 'usb_chargers', 'pet' => 'pet_friendly'
  }.freeze
  PRIVATE_INSURER = /\Aparticular\b/
  UFS = %w[AC AL AP AM BA CE DF ES GO MA MT MS MG PA PB PR PE PI RJ RN RS RO RR SC SP SE TO].freeze

  module_function

  def plain(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  def list(value)
    Array(value).map { |item| item.to_s.strip }.compact_blank
  end

  def private_insurer?(name)
    plain(name).match?(PRIVATE_INSURER)
  end

  # "Todos os planos Unimed" is the Dashboard's way of saying "every plan".
  def all_plans?(name)
    plain(name).start_with?('todos os planos', 'todos planos')
  end

  def cents(value)
    (BigDecimal(value.to_s) * 100).round.to_i
  end

  def on_request?(row)
    row['preco_sob_consulta'] == true || BigDecimal((row['valor_procedimento'] || row['valor'] || 0).to_s) >= ON_REQUEST_SENTINEL
  end

  # Procedure price (the private base price): { price_state:, base_price_cents: }.
  def procedure_price(row)
    return { price_state: 'on_request', base_price_cents: nil } if on_request?(row)
    return { price_state: 'unset', base_price_cents: nil } if row['valor'].nil?
    return { price_state: 'free', base_price_cents: nil } if BigDecimal(row['valor'].to_s).zero?

    { price_state: 'amount', base_price_cents: cents(row['valor']) }
  end

  # PPCP line: { price_state:, amount_cents: }.
  def ppcp_price(row, insurer:)
    return { price_state: 'on_request', amount_cents: nil } if on_request?(row)
    return { price_state: insurer ? 'covered' : 'free', amount_cents: nil } if BigDecimal(row['valor_procedimento'].to_s).zero?

    { price_state: 'amount', amount_cents: cents(row['valor_procedimento']) }
  end

  # "Dra. Ana Souza" => ['dra', 'Ana Souza'].
  def split_prefix(name)
    match = name.to_s.strip.match(PREFIX)
    return [nil, name.to_s.strip] unless match

    [match[1].downcase, match.post_match.strip]
  end

  # The first "CRM 12345 SP" / "CRM-SP 12345" in the education lines.
  def council(lines)
    lines.each do |line|
      match = line.match(COUNCIL)
      next unless match

      uf = [match[2], match[4]].compact.map(&:upcase).find { |value| UFS.include?(value) }
      return { council: match[1].upcase, council_number: match[3], council_uf: uf }
    end
    {}
  end

  def payment_method(text)
    PAYMENT_METHODS.find { |term, _| plain(text).include?(term) }&.last
  end

  def infrastructure_item(text)
    INFRASTRUCTURE.find { |term, _| plain(text).include?(term) }&.last
  end

  # Dashboard phones are strings or { setor/numero/responsavel } objects.
  def phones(value) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    Array(value).filter_map do |phone|
      next { 'sector' => '', 'number' => phone.to_s.strip, 'responsible' => '' } unless phone.is_a?(Hash)

      number = phone['numero'] || phone['number'] || phone['telefone']
      next if number.blank?

      { 'sector' => (phone['setor'] || phone['sector'] || phone['tipo']).to_s, 'number' => number.to_s,
        'responsible' => (phone['responsavel'] || phone['responsible']).to_s }
    end
  end

  def zip_code(value)
    digits = value.to_s.gsub(/\D/, '')
    digits.presence
  end

  def policy_state(rules)
    rules.any? ? 'rules' : 'unset'
  end
end
