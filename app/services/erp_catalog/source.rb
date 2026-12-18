# The items of the clinic's ERP, by category, for linking the clinic records
# (units, insurers, plans, procedures, professionals) to them: the record keeps
# the item's code in `integration_code` (what the AI books with) and its name in
# `integration_name`.
#
# A source takes the account's integration and answers, for each category it
# can list (`categories`), `items(category, scope)` => [{ code:, name: }], with
# `code` in the format n8n sends to the ERP. Plans are listed per insurer: their
# scope is the insurer's code. Lists are cached for an hour per integration; a
# failure talking to the ERP raises Error with a message the screen can show.
class ErpCatalog::Source
  class Error < StandardError; end

  CATEGORIES = %w[units insurers plans procedures professionals].freeze
  SEARCH_LIMIT = 50
  LIST_TTL = 1.hour
  # The source class of each ERP that can list its items, by `erp_sources` id.
  SOURCES = { 2 => 'ErpCatalog::Sources::Erp2' }.freeze

  attr_reader :integration

  # The account's ERP is "connected" when it has an integration row; nil otherwise.
  def self.integration_for(account)
    account.erp_source_id && account.account_integrations.find_by(erp_source_id: account.erp_source_id)
  end

  # The source of the account's connected ERP, nil without one or when the ERP can't list its items.
  def self.for(account, integration = integration_for(account))
    SOURCES[account.erp_source_id]&.constantize&.new(integration) if integration
  end

  def initialize(integration)
    @integration = integration
  end

  def categories
    raise NotImplementedError
  end

  # Up to SEARCH_LIMIT items whose name has `query` (accents and case ignored).
  def search(category, query, scope: nil, refresh: false)
    term = normalize(query)
    list = items(category, scope: scope, refresh: refresh)
    list = list.select { |item| normalize(item[:name]).include?(term) } if term.present?
    list.first(SEARCH_LIMIT)
  end

  def find(category, code, scope: nil)
    items(category, scope: scope).find { |item| item[:code] == code.to_s }
  end

  def items(category, scope: nil, refresh: false)
    key = ['erp_catalog', integration.id, integration.updated_at.to_i, category, scope]
    Rails.cache.fetch(key, expires_in: LIST_TTL, force: refresh) { fetch(category, scope) }
  end

  private

  def fetch(_category, _scope)
    raise NotImplementedError
  end

  def normalize(text)
    I18n.transliterate(text.to_s).downcase.strip
  end
end
