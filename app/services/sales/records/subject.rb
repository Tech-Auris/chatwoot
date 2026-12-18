# What a hiring records query is about: an account, a proposal, or both. A
# sale's terms acceptance is saved with the proposal only (the account does
# not exist yet when the customer signs), so the account's records are the
# ones on the account plus the ones on every proposal converted into it.
class Sales::Records::Subject
  attr_reader :account, :quote

  def self.find(account_id: nil, quote_id: nil)
    quote = SalesQuote.find(quote_id) if quote_id.present?
    account = account_id.present? ? Account.find(account_id) : quote&.account
    raise ActiveRecord::RecordNotFound, 'Informe account_id ou quote_id' if account.nil? && quote.nil?

    new(account: account, quote: quote)
  end

  def initialize(account:, quote:)
    @account = account
    @quote = quote
  end

  def quote_ids
    @quote_ids ||= ([quote&.id] + (account ? SalesQuote.where(account_id: account.id).pluck(:id) : [])).compact.uniq
  end

  def quotes
    SalesQuote.where(id: quote_ids).order(:created_at)
  end

  # The proposal the account was hired from: the one asked for, or the newest
  # converted into the account.
  def hiring_quote
    @hiring_quote ||= quote || quotes.where(status: :converted).last || quotes.last
  end

  def terms_acceptances
    scope = TermsAcceptance.where(sales_quote_id: quote_ids)
    scope = scope.or(TermsAcceptance.where(account_id: account.id)) if account
    scope.includes(:terms_version).order(:created_at, :id)
  end

  def contracts
    scope = SalesContract.where(sales_quote_id: quote_ids)
    scope = scope.or(SalesContract.where(account_id: account.id)) if account
    scope.order(:created_at, :id)
  end

  def identity
    {
      account: account && { id: account.id, name: account.name, status: account.status },
      quote: quote && { id: quote.id, name: quote.company_name.presence || quote.prospect_name, status: quote.status }
    }
  end
end
