# Super Admin → Financeiro → Renovações: the license periods (LicenseRenewal)
# of the semiannual and annual customers who pay by hand — which are coming
# due, which are late, the paid and the cancelled ones —, and the sales still
# waiting for their first payment.
#
# The customer pays on the renewal page; here the consultant releases the
# boleto and the recurring card, negotiates the amount, cancels a renewal
# (clause 9.4: the account is suspended at once) and the finance team
# registers a payment that came in by hand.
class SuperAdmin::Financial::PixRenewalsController < SuperAdmin::ApplicationController
  rescue_from Integrations::Stripe::Client::Unauthorized do |e|
    render json: { error: "Credencial do Stripe inválida: #{e.message}" }, status: :unauthorized
  end

  rescue_from Integrations::Stripe::Client::InvalidRequest do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  rescue_from Integrations::Stripe::Client::ProviderUnavailable do |e|
    render json: { error: "Stripe indisponível: #{e.message}" }, status: :bad_gateway
  end

  rescue_from Billing::LicenseRenewalService::InvalidTransition, Sales::RegisterPixPaymentService::InvalidTransition do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  before_action :ensure_configured, only: [:invoice, :pay, :register_sale]

  def index; end

  def data
    render json: {
      renewals: listed_renewals.map { |renewal| serialize(renewal) },
      awaiting_first_payment: awaiting_first_payment.map { |quote| serialize_quote(quote) },
      meta: {
        alert_count: LicenseRenewal.alerting.count,
        overdue_count: LicenseRenewal.overdue.count,
        alert_window_days: LicenseRenewal::ALERT_WINDOW_DAYS,
        sources: Integrations::Stripe::Client::PAID_VIA_SOURCES
      }
    }
  end

  def invoice
    renewal = service.issue_invoice!

    render json: { renewal: serialize(renewal) }
  end

  def pay
    renewal = service.register_payment!(paid_via: params[:paid_via])

    render json: { renewal: serialize(renewal) }
  end

  def cancel
    renewal = service.cancel!(reason: params[:reason])

    render json: { renewal: serialize(renewal) }
  end

  def enable_option
    render json: { renewal: serialize(service.enable_option!(params[:option])) }
  end

  def adjust_amount
    renewal = service.adjust_amount!(amount: params[:amount], reason: params[:reason])

    render json: { renewal: serialize(renewal) }
  end

  # The first PIX of a sale: settles it, creates the account and opens the
  # period that comes after.
  def register_sale
    quote = SalesQuote.find(params[:sales_quote_id])
    result = Sales::RegisterPixPaymentService.new(quote: quote, paid_via: params[:paid_via]).perform

    render json: { renewal: serialize(result.renewal), account_name: result.account.name }, status: :created
  end

  private

  def service
    @service ||= Billing::LicenseRenewalService.new(renewal: LicenseRenewal.find(params[:id]))
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  def ensure_configured
    return if client.configured?

    render json: { error: 'Stripe não está configurado. Salve a Stripe Secret Key em Settings → Stripe.' },
           status: :unprocessable_entity
  end

  # Open periods first and by due date, which is the order somebody works them
  # in; the late, paid and cancelled ones show up when asked for.
  def listed_renewals
    scope = LicenseRenewal.includes(:sales_quote, account: :account_subscription)
    case params[:status]
    when 'overdue' then scope.overdue.order(:due_on)
    when 'paid' then scope.status_paid.order(paid_at: :desc)
    when 'cancelled' then scope.status_cancelled.order(cancelled_at: :desc)
    else scope.open_periods.order(:due_on)
    end
  end

  # A sale settled outside Stripe stops at "signed" until somebody confirms the
  # money — a PIX at Banco Inter, or a card in instalments through the AsaaS
  # link. Nothing else in the product moves it, which is what this screen is for.
  def awaiting_first_payment
    SalesQuote.awaiting_manual_payment.order(:created_at)
  end

  def serialize(renewal)
    {
      id: renewal.id,
      account_name: renewal.account.name,
      customer_name: renewal.customer_name,
      reference_month: renewal.due_on.strftime('%m/%Y'),
      due_on: renewal.due_on,
      amount: renewal.amount_override || renewal.amount,
      amount_override: renewal.amount_override,
      override_reason: renewal.override_reason,
      payment_method: renewal.payment_method,
      status: renewal.status,
      overdue: renewal.overdue?,
      alerting: renewal.open? && renewal.due_on <= Date.current + LicenseRenewal::ALERT_WINDOW_DAYS,
      billing_cycle: renewal.billing_cycle,
      hosted_invoice_url: renewal.hosted_invoice_url,
      renewal_url: renewal.public_url,
      boleto_enabled: renewal.boleto_available?,
      card_recurring_enabled: renewal.card_recurring_available?,
      cancellable: renewal.cancellable?,
      cancelled_at: renewal.cancelled_at,
      cancel_reason: renewal.cancel_reason,
      paid_via: renewal.paid_via,
      paid_at: renewal.paid_at,
      history: history(renewal)
    }
  end

  def history(renewal)
    renewal.account.billing_events.where(event: AccountBillingEvent::RENEWAL_EVENTS)
           .where("metadata->>'license_renewal_id' = ?", renewal.id.to_s).order(:created_at)
           .map { |event| { event: event.event, at: event.created_at, metadata: event.metadata.except('license_renewal_id') } }
  end

  def serialize_quote(quote)
    {
      id: quote.id,
      customer_name: quote.company_name.presence || quote.prospect_name,
      prospect_email: quote.prospect_email,
      amount: quote.total_amount,
      billing_cycle: quote.billing_cycle,
      payment_method: quote.payment_method,
      asaas_invoice_url: quote.asaas_invoice_url,
      signed_at: quote.terms_acceptances.status_signed.maximum(:signed_at)
    }
  end
end
