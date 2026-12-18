# Finds accounts and proposals by name, e-mail, document (CPF/CNPJ) or id,
# with only what tells them apart. A proposal not converted yet is found too.
class Sales::Records::SearchService
  LIMIT = 20

  def initialize(query)
    @query = query.to_s.strip
    @digits = @query.gsub(/\D/, '')
  end

  def perform
    return { accounts: [], quotes: [] } if @query.length < 2

    { accounts: accounts.map { |account| serialize_account(account) }, quotes: quotes.map { |quote| serialize_quote(quote) } }
  end

  private

  def accounts
    scope = Account.where('LOWER(name) LIKE :like OR LOWER(email_contact) LIKE :like', like: like)
    scope = scope.or(Account.where(id: @query.to_i)) if id_query?
    scope = scope.or(Account.where(id: SalesQuote.where(id: document_quote_ids).select(:account_id))) if document_query?
    scope.order(:name).limit(LIMIT)
  end

  def quotes
    scope = SalesQuote.where('LOWER(prospect_name) LIKE :like OR LOWER(company_name) LIKE :like OR LOWER(prospect_email) LIKE :like', like: like)
    scope = scope.or(SalesQuote.where(id: @query.to_i)).or(SalesQuote.where(account_id: @query.to_i)) if id_query?
    scope = scope.or(SalesQuote.where(id: document_quote_ids)) if document_query?
    scope.order(created_at: :desc).limit(LIMIT)
  end

  def like
    "%#{ActiveRecord::Base.sanitize_sql_like(@query.downcase)}%"
  end

  def id_query?
    @query.match?(/\A\d{1,9}\z/)
  end

  # CPF has 11 digits and CNPJ 14; the stored value may carry the mask.
  def document_query?
    [11, 14].include?(@digits.length)
  end

  def document_quote_ids
    SalesQuote.where("regexp_replace(coalesce(prospect_document, ''), '\\D', '', 'g') = :d OR " \
                     "regexp_replace(coalesce(company_document, ''), '\\D', '', 'g') = :d", d: @digits).select(:id)
  end

  def serialize_account(account)
    { id: account.id, name: account.name, status: account.status, created_at: Sales::Records::Format.time(account.created_at) }
  end

  def serialize_quote(quote)
    {
      id: quote.id, name: quote.company_name.presence || quote.prospect_name, contact_name: quote.prospect_name,
      status: quote.status, account_id: quote.account_id, created_at: Sales::Records::Format.time(quote.created_at)
    }
  end
end
