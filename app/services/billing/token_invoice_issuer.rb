# Keeps a token invoice just issued in Stripe (Financial::TokenBillingService)
# in `token_invoices`, with its usage report, opens its boleto in Asaas when
# the account pays by boleto, and announces it to the customer (day 1 notice).
#
# A boleto that cannot be opened (no CPF/CNPJ, Asaas down) does not undo the
# invoice: it is recorded in the history and the customer pays by the link.
class Billing::TokenInvoiceIssuer
  pattr_initialize [:account!, :invoice!, :period!, :due_on!, :items!]

  def perform
    token_invoice = record!
    account.billing_events.create!(event: 'token_invoice_issued',
                                   metadata: { invoice_id: invoice.id, period: period, amount: token_invoice.amount, due_on: due_on.iso8601 })
    open_boleto!(token_invoice) if account.token_payment_method_boleto? && token_invoice.status_open?
    announce!(token_invoice)
    token_invoice
  end

  private

  # Charged on the spot (`charge_cards`), it is born paid.
  def record!
    paid = invoice.status == 'paid'
    account.token_invoices.create!(
      stripe_invoice_id: invoice.id, period: period, due_on: due_on, amount: invoice.total,
      hosted_invoice_url: invoice.hosted_invoice_url, status: paid ? :paid : :open, paid_at: (Time.current if paid),
      items: items.map { |item| item.slice(:category, :quantity, :amount) }
    )
  end

  def open_boleto!(token_invoice)
    asaas = Integrations::Asaas::Client.new
    charge = asaas.create_payment(customer_id: asaas_customer_id(asaas), billing_type: 'BOLETO', value_cents: token_invoice.amount,
                                  due_date: due_on, description: "Tokens da IA Auris · #{period}", external_reference: invoice.id)
    token_invoice.update!(asaas_payment_id: charge['id'], boleto_url: charge['bankSlipUrl'].presence || charge['invoiceUrl'])
  rescue StandardError => e
    account.billing_events.create!(event: 'token_boleto_failed', metadata: { invoice_id: invoice.id, error: e.message.truncate(250) })
  end

  # The customer of the proposal in Asaas, found or created by its CPF/CNPJ.
  def asaas_customer_id(asaas)
    quote = SalesQuote.where(account_id: account.id).order(:created_at).last
    raise ArgumentError, 'conta sem proposta com CPF/CNPJ para o boleto' if quote.nil?
    return quote.asaas_customer_id if quote.asaas_customer_id.present?

    document = quote.company_document.presence || quote.prospect_document
    existing = asaas.find_customer(cpf_cnpj: document)
    return existing['id'] if existing.is_a?(Hash) && existing['id'].present?

    asaas.create_customer(name: debtor_name(quote), email: quote.prospect_email, cpf_cnpj: document, phone: quote.prospect_phone)['id']
  end

  def debtor_name(quote)
    quote.billing_name.presence || quote.company_name.presence || quote.prospect_name
  end

  def announce!(token_invoice)
    token_invoice.update!(issued_notice_at: Time.current)
    Billing::TokenNoticeJob.perform_later(account.id, 'token_issued', Billing::TokenNoticeService.invoice_cycle(token_invoice), token_invoice.id)
  end
end
