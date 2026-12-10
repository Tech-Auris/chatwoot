# Turns the monthly token-usage spreadsheet into one invoice per customer.
#
# The finance team exports usage per account (text messages, media/transcription
# answers, audio messages); each category is billed at a catalog price, so the
# invoice reproduces what they issue by hand today: quantity × unit price, one
# line per category.
#
# `preview` computes the money without touching Stripe, which is the whole point
# of the flow — the team reconciles the totals before a single invoice exists.
class Financial::TokenBillingService
  CATEGORIES = %i[text media audio].freeze

  # Stripe states of an invoice that really billed the customer. A voided one
  # was cancelled on purpose, and a draft is what a failed issue left behind:
  # neither should stop the period from being billed again.
  BILLED_STATUSES = %w[open paid uncollectible].freeze
  # Results that left an invoice with the customer (charged or not).
  ISSUED_STATUSES = %w[issued charged charge_failed].freeze
  # How far back a customer's invoices are read to find the period's one.
  INVOICE_LOOKBACK = 100

  class MissingPrices < StandardError; end
  class MissingPeriod < StandardError; end

  attr_reader :prices, :period

  # `prices` maps each category to a Stripe price id. `period` (e.g. 2026-11) is
  # stamped on every invoice and is what keeps a month from being billed twice.
  def initialize(prices:, period: nil, client: nil)
    @prices = prices.symbolize_keys
    @period = period.to_s.strip
    @client = client
  end

  def preview(rows)
    ensure_period!
    catalog = price_catalog
    @seen_accounts = Set.new
    lines = rows.map { |row| build_line(row, catalog) }

    {
      lines: lines,
      total_amount: lines.sum { |line| line[:billable] ? line[:total_amount] : 0 },
      billable_count: lines.count { |line| line[:billable] },
      currency: catalog.values.first&.currency || 'brl',
      prices_used: resolved_prices
    }
  end

  # What each category was actually priced at. An automation that never picked
  # the prices itself has no other way to check it billed at the amount it
  # meant to — and a price silently swapped on the screen would otherwise only
  # show up on the customer's invoice.
  def resolved_prices
    price_catalog.transform_values do |price|
      { price_id: price.id, product_id: price.try(:product), unit_amount: price.unit_amount,
        currency: price.currency, nickname: price.try(:nickname) }
    end
  end

  # Issues one invoice per billable row. A failure on one customer must not
  # abort the batch: the remaining invoices still go out and the report says
  # exactly which ones did not.
  #
  # The due date is the system's (TokenInvoice.due_on_for): day 5 of the month,
  # or 4 days after a late issue. The card of the customer is charged on it
  # (Billing::TokenInvoiceLadder); with `charge_cards` it is charged on the
  # spot instead. Every invoice is kept in `token_invoices`, gets its boleto
  # when the account pays by boleto, and is announced to the customer
  # (Billing::TokenNoticeService, `token_issued`).
  def perform(rows, description: nil, charge_cards: false)
    preview(rows)[:lines].map do |line|
      next skipped_result(line) unless line[:billable]

      issue(line, description: description, card_id: (line.dig(:card, :id) if charge_cards))
    end
  end

  def due_on
    @due_on ||= TokenInvoice.due_on_for(today)
  end

  private

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  # Prices are read once and kept: the amount shown in the preview has to be the
  # same amount charged, and re-reading per row would let a price edited midway
  # bill something the team never saw.
  def price_catalog
    @price_catalog ||= begin
      ids = prices.values_at(*CATEGORIES).compact_blank
      raise MissingPrices, 'Escolha o preço de cada categoria antes de continuar' if ids.size < CATEGORIES.size

      found = client.list_prices.data.index_by(&:id)
      missing = ids.reject { |id| found.key?(id) }
      raise MissingPrices, "Preço não encontrado no Stripe: #{missing.join(', ')}" if missing.any?

      CATEGORIES.index_with { |category| found[prices[category]] }
    end
  end

  def build_line(row, catalog)
    account = Account.find_by(id: row[:account_id])
    items = build_items(row, catalog)
    issue = row_issue(account, items)

    {
      # Shown on the reconciliation so the team sees who is charged on the card
      # before anything is issued.
      card: (saved_card(account) if issue.nil?),
      account_id: row[:account_id],
      account_name: account&.name || row[:account_name],
      quantities: CATEGORIES.index_with { |category| quantity_for(row, category) },
      items: items,
      total_amount: items.sum { |item| item[:amount] },
      # Everything that stops this row from becoming an invoice, said plainly so
      # the team fixes the spreadsheet instead of guessing.
      issue: issue,
      billable: issue.nil?
    }
  end

  def ensure_period!
    raise MissingPeriod, 'Informe o período antes de emitir (ex.: 2026-11)' if period.blank?
  end

  def row_issue(account, items)
    account_issue(account) || usage_issue(account, items)
  end

  def account_issue(account)
    return 'conta não encontrada' if account.nil?
    return 'cobrança de tokens desativada para esta conta' unless account.token_billing_enabled?

    'conta sem cliente do Stripe vinculado' if account.stripe_customer_id.blank?
  end

  def usage_issue(account, items)
    return 'consumo zerado' if items.empty?
    return 'cliente repetido na planilha' unless @seen_accounts.add?(account.id)

    billed = period_invoice(account)
    "já faturado neste período (fatura #{billed.try(:number).presence || billed.id})" if billed
  end

  # Read per customer rather than through Stripe's search, which only sees an
  # invoice about a minute after it is created — exactly the window of a batch
  # issued twice in a row.
  def period_invoice(account)
    client.list_invoices(customer_id: account.stripe_customer_id, limit: INVOICE_LOOKBACK).data.find do |invoice|
      metadata = invoice.metadata || {}
      BILLED_STATUSES.include?(invoice.status) &&
        metadata[Integrations::Stripe::Client::BILLING_SOURCE_METADATA_KEY] == 'token_batch' &&
        metadata[Integrations::Stripe::Client::BILLING_PERIOD_METADATA_KEY] == period
    end
  end

  def build_items(row, catalog)
    CATEGORIES.filter_map do |category|
      quantity = quantity_for(row, category)
      next if quantity.zero?

      price = catalog[category]
      { category: category, price_id: price.id, quantity: quantity, unit_amount: price.unit_amount,
        amount: price.unit_amount.to_i * quantity, description: price_description(price) }
    end
  end

  def quantity_for(row, category)
    row[category].to_i.clamp(0, Float::INFINITY)
  end

  def price_description(price)
    price.try(:nickname).presence || price.id
  end

  def saved_card(account)
    card = client.saved_card(account.stripe_customer_id)
    return if card.nil?

    { id: card.id, brand: card.card.brand, last4: card.card.last4 }
  end

  # A customer charged on the card on the due date is not mailed Stripe's
  # "pay now" invoice: our own notice says when the card is charged.
  def issue(line, description:, card_id:)
    account = Account.find(line[:account_id])
    invoice = create_invoice(account, line, description: description, card_id: card_id)
    token_invoice = Billing::TokenInvoiceIssuer.new(account: account, invoice: invoice, period: period, due_on: due_on,
                                                    items: line[:items]).perform

    line.slice(:account_id, :account_name, :total_amount)
        .merge(issue_status(invoice, card_id), invoice_id: invoice.id, invoice_number: invoice.try(:number),
                                               invoice_url: invoice.try(:hosted_invoice_url), boleto_url: token_invoice.boleto_url)
  rescue Integrations::Stripe::Client::Error => e
    line.slice(:account_id, :account_name, :total_amount).merge(status: 'failed', error: e.message)
  end

  def create_invoice(account, line, description:, card_id:)
    client.create_invoice(
      customer_id: account.stripe_customer_id,
      items: line[:items].map { |item| { price_id: item[:price_id], quantity: item[:quantity] } },
      days_until_due: (due_on - today).to_i,
      description: description,
      metadata: token_metadata,
      payment_method_id: card_id,
      send_email: card_id.nil? && !account.token_payment_method_card?
    )
  end

  def today
    Time.current.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date
  end

  # A declined card leaves the invoice open with no e-mail sent: the team has to
  # send its link by hand, so the report says so.
  def issue_status(invoice, card_id)
    return { status: 'issued' } if card_id.nil?
    return { status: 'charged' } if invoice.status == 'paid'

    { status: 'charge_failed', error: 'cartão recusado — envie o link da fatura ao cliente' }
  end

  # Stamped so a token invoice is recognizable later — both to report on the
  # batch and to notice a period billed twice.
  def token_metadata
    { Integrations::Stripe::Client::BILLING_SOURCE_METADATA_KEY => 'token_batch',
      Integrations::Stripe::Client::BILLING_PERIOD_METADATA_KEY => period }
  end

  def skipped_result(line)
    line.slice(:account_id, :account_name, :total_amount).merge(status: 'skipped', error: line[:issue])
  end
end
