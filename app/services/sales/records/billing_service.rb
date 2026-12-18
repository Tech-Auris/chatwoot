# The financial side of the hiring: the plan sold, the AsaaS instalments of the
# proposal, renewals and upgrades, the Stripe invoices (subscription and token
# usage), the token card and the delinquency state. AsaaS and Stripe are read
# live; when one of them fails, what the database has is returned and the
# source is flagged `indisponivel`.
class Sales::Records::BillingService
  include Sales::Records::Format

  STRIPE_PAGE_SIZE = 100
  STRIPE_MAX_PAGES = 20

  def initialize(subject, asaas: Integrations::Asaas::Client.new(timeout: 8), stripe: Integrations::Stripe::Client.new)
    @subject = subject
    @account = subject.account
    @quote = subject.hiring_quote
    @asaas = asaas
    @stripe = stripe
    @sources = {}
  end

  def perform
    @subject.identity.merge(
      plan: plan,
      asaas_charges: asaas_charges,
      stripe_invoices: stripe_invoices,
      token_invoices: token_invoices,
      token_card: token_card,
      renewals: renewals,
      upgrades: upgrades,
      delinquency: delinquency,
      sources: @sources
    )
  end

  private

  def plan # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    subscription = @account&.account_subscription
    return if @quote.nil? && subscription.nil?

    {
      billing_cycle: subscription&.billing_cycle || @quote&.billing_cycle,
      payment_method: subscription&.payment_method || @quote&.payment_method,
      cycle_started_on: subscription&.cycle_started_on&.iso8601,
      gateway: gateway
    }.merge(quote_amounts)
  end

  def quote_amounts
    return {} if @quote.nil?

    {
      sales_quote_id: @quote.id, payment_label: @quote.payment_method_label,
      subtotal: money(@quote.subtotal_amount), discount: money(@quote.effective_discount_amount),
      discount_summary: @quote.effective_discount_summary,
      total: money(@quote.effective_total_amount), charged: money(@quote.effective_charge_amount),
      items: @quote.items.map { |item| { name: item.name, quantity: item.quantity, total: money(item.total_amount) } }
    }
  end

  def gateway
    return if @quote.nil?
    return 'PIX Inter' if @quote.payment_method_pix?
    return 'AsaaS' if @quote.asaas_installment_id.present?

    'Stripe' if @quote.payment_method_card? || @quote.payment_method_card_recurring?
  end

  # Charges of the proposals, renewals and upgrades that went through AsaaS.
  def asaas_charges
    charges = asaas_sources.map { |origin, record| asaas_charge(origin, record) }
    @sources[:asaas] ||= 'ok' if charges.any?
    charges
  end

  def asaas_sources
    quotes = @subject.quotes.where.not(asaas_installment_id: nil).map { |quote| ["proposta ##{quote.id}", quote] }
    return quotes if @account.nil?

    quotes +
      LicenseRenewal.where(account: @account).where.not(asaas_installment_id: nil).map { |renewal| ["renovação ##{renewal.id}", renewal] } +
      UpgradeOrder.where(account: @account).where.not(asaas_installment_id: nil).map { |order| ["upgrade ##{order.id}", order] }
  end

  def asaas_charge(origin, record)
    { origin: origin, payments: asaas_payments(record.asaas_installment_id) }
  rescue Integrations::Asaas::Client::Error => e
    Rails.logger.warn("[Sales::Records] AsaaS unavailable for #{origin}: #{e.class}")
    @sources[:asaas] = UNAVAILABLE
    { origin: origin, status: UNAVAILABLE, payments: local_payments(record) }
  end

  # A charge paid at once leaves a single payment id (`pay_...`) where an
  # instalment book leaves the book's id.
  def asaas_payments(id)
    payments = id.start_with?('pay_') ? [@asaas.payment(id)] : @asaas.list_installment_payments(id)
    payments.map do |payment|
      { number: payment['installmentNumber'] || 1, due_date: payment['dueDate'], value: money((payment['value'].to_d * 100).round),
        status: payment['status'], paid_on: payment['paymentDate'] || payment['clientPaymentDate'], billing_type: payment['billingType'] }
    end
  end

  # What the AsaaS webhook recorded, for proposals only.
  def local_payments(record)
    return [] unless record.is_a?(SalesQuote)

    SalesAsaasInstallmentPayment.where(sales_quote: record).order(:installment_number).map do |payment|
      { number: payment.installment_number, due_date: payment.due_date&.iso8601, value: money(payment.amount_cents),
        status: payment.status, paid_on: payment.paid_at&.to_date&.iso8601, source: 'registro_local' }
    end
  end

  def stripe_invoices
    customer_id = @account&.stripe_customer_id.presence || @quote&.stripe_customer_id.presence
    return [] if customer_id.blank?

    invoices = fetch_stripe_invoices(customer_id).map { |invoice| serialize_invoice(invoice) }
    @sources[:stripe] = 'ok'
    invoices
  rescue Integrations::Stripe::Client::Error => e
    Rails.logger.warn("[Sales::Records] Stripe unavailable: #{e.class}")
    @sources[:stripe] = UNAVAILABLE
    UNAVAILABLE
  end

  def fetch_stripe_invoices(customer_id)
    invoices = []
    STRIPE_MAX_PAGES.times do
      page = @stripe.list_invoices(customer_id: customer_id, limit: STRIPE_PAGE_SIZE, starting_after: invoices.last&.id)
      invoices.concat(page.data)
      break unless page.has_more
    end
    invoices
  end

  def serialize_invoice(invoice) # rubocop:disable Metrics/AbcSize
    {
      id: invoice.id, number: invoice.number, status: invoice.status, description: invoice.description,
      created_at: time(Time.zone.at(invoice.created)), due_date: invoice.due_date && time(Time.zone.at(invoice.due_date)),
      total: money(invoice.total), amount_paid: money(invoice.amount_paid), amount_due: money(invoice.amount_due),
      lines: Array(invoice.lines&.data).map { |line| { description: line.description, quantity: line.quantity, amount: money(line.amount) } }
    }
  end

  # Token usage detail kept since 09/12/2026; older months are in the Stripe
  # invoice lines.
  def token_invoices
    return [] if @account.nil?

    TokenInvoice.where(account: @account).order(:period).map do |invoice|
      { period: invoice.period, status: invoice.status, due_on: invoice.due_on.iso8601, amount: money(invoice.amount),
        paid_at: time(invoice.paid_at), stripe_invoice_id: invoice.stripe_invoice_id,
        items: invoice.items.map { |item| { category: item['category'], quantity: item['quantity'], amount: money(item['amount']) } } }
    end
  end

  def token_card
    { status: token_card_status, account_method: @account&.token_payment_method, missing_since: time(@account&.token_payment_missing_since) }
  end

  def token_card_status # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return 'cadastrado' if [@account&.token_payment_method_id, @quote&.token_payment_method_id].any?(&:present?)
    return 'dispensado' if @quote&.token_card_waived_at.present? || @account&.token_payment_method_boleto?

    'faltando'
  end

  def renewals
    return [] if @account.nil?

    LicenseRenewal.where(account: @account).order(:due_on).map do |renewal|
      { id: renewal.id, due_on: renewal.due_on.iso8601, amount: money(renewal.amount), amount_override: money(renewal.amount_override),
        status: renewal.status, payment_method: renewal.payment_method, paid_via: renewal.paid_via, paid_at: time(renewal.paid_at),
        terms_accepted_at: time(renewal.terms_accepted_at), cancelled_at: time(renewal.cancelled_at) }
    end
  end

  def upgrades
    return [] if @account.nil?

    UpgradeOrder.where(account: @account).order(:created_at).map do |order|
      { id: order.id, summary: order.summary, kind: order.kind, charge_amount: money(order.charge_amount),
        payment_label: order.payment_label, status: order.status, created_at: time(order.created_at), paid_at: time(order.paid_at) }
    end
  end

  def delinquency
    return if @account.nil?

    {
      account_status: @account.status,
      overdue_since: time(@account.billing_overdue_since),
      suspension_on: Billing::DelinquencyLadder.new(@account).suspension_on&.iso8601,
      suspended_at: time(@account.billing_suspended_at),
      ai_hold_reasons: @account.billing_ai_hold_reasons
    }
  end
end
