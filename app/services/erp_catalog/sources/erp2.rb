# The items of ERP 2 (`erp_sources` id 2), read with Erp2::Client. Codes are the
# ERP's numeric ids, as n8n sends them when booking.
#
# - units: `company/list-unity` (the head office and the units)
# - insurers: `insurance/list`; plans: the `planos` of the insurer whose code is the scope
# - procedures: `procedures/list`
# - professionals: `professional/list?ativo=1`
class ErpCatalog::Sources::Erp2 < ErpCatalog::Source
  def categories
    CATEGORIES
  end

  private

  def fetch(category, scope)
    category == 'plans' ? plans(scope) : send(category)
  end

  def insurers
    get('insurance/list').map { |row| item(row['convenio_id'], row['nome']) }
  end

  def procedures
    get('procedures/list').map { |row| item(row['procedimento_id'], row['nome']) }
  end

  def professionals
    get('professional/list', ativo: 1).map { |row| item(row['profissional_id'], row['nome']) }
  end

  # `content` holds the head office and the units in separate lists.
  def units
    content = get('company/list-unity')
    rows = content.is_a?(Hash) ? content.values.select { |value| value.is_a?(Array) }.flatten : Array(content)
    rows.map { |row| item(row['unidade_id'], row['nome_fantasia'] || row['nome']) }.uniq { |unit| unit[:code] }
  end

  def plans(insurer_code)
    return [] if insurer_code.blank?

    insurer = get('insurance/list').find { |row| row['convenio_id'].to_s == insurer_code.to_s }
    Array(insurer&.dig('planos')).map { |row| item(row['plano_id'] || row['id'], row['plano'] || row['nome']) }
  end

  def item(code, name)
    { code: code.to_s, name: name.presence || code.to_s }
  end

  def get(path, query = {})
    Erp2::Client.new(integration).get(path, query)
  rescue Erp2::Client::Error => e
    raise ErpCatalog::Source::Error, I18n.t("erp_catalog.errors.#{e.reason}", status: e.status)
  end
end
