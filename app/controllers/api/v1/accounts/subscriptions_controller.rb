# Settings → Minha assinatura: what the customer has contracted, their token
# usage, what is pending, and the self-service upgrade.
class Api::V1::Accounts::SubscriptionsController < Api::V1::Accounts::BaseController
  INVOICE_LIMIT = 50
  TOKEN_INVOICE_SOURCE = 'token_batch'.freeze

  before_action :check_authorization

  rescue_from Billing::UpgradeCheckoutService::Error do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  rescue_from Integrations::Stripe::Client::Error do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    render json: {
      subscription: subscription && serialize_subscription,
      token_invoices: token_invoices,
      token_payment: token_payment,
      pending: { invoices: open_invoices, renewals: pending_renewals, orders: pending_orders }
    }
  end

  def catalog
    return render json: { items: [] } if subscription.nil?

    render json: { items: Billing::UpgradeCatalog.new(billing_cycle: subscription.billing_cycle, held: subscription.held_quantities).items }
  end

  def preview
    render json: checkout_service.preview
  end

  def create_order
    render json: serialize_order(checkout_service.perform)
  end

  def order_status
    render json: serialize_order(Current.account.upgrade_orders.find(params[:order_id]))
  end

  # "Cadastrar/trocar cartão" of the tokens: a Stripe setup session; the
  # webhook saves the card on the account (Billing::TokenPaymentMethod).
  def token_card
    if Current.account.stripe_customer_id.blank?
      return render json: { error: I18n.t('errors.subscription.no_stripe_customer') },
                    status: :unprocessable_entity
    end

    back = "#{ENV.fetch('FRONTEND_URL', '').chomp('/')}/app/accounts/#{Current.account.id}/settings/subscription"
    session = Integrations::Stripe::Client.new.create_setup_session(
      customer_id: Current.account.stripe_customer_id, urls: { success: "#{back}?token_card=saved", cancel: back },
      metadata: { account_id: Current.account.id }
    )
    render json: { url: session.url }
  end

  private

  def check_authorization
    authorize :account_subscription, :"#{action_name}?"
  end

  def subscription
    Current.account.account_subscription
  end

  def checkout_service
    Billing::UpgradeCheckoutService.new(
      account: Current.account, user: Current.user, kind: params[:kind],
      lines: Array(params[:items]).map { |item| item.permit(:price_id, :quantity).to_h.symbolize_keys },
      payment_method: params[:payment_method], installments: params[:installments]
    )
  end

  def serialize_subscription
    {
      billing_cycle: subscription.billing_cycle, payment_method: subscription.payment_method,
      stripe_recurring: subscription.stripe_recurring?, renews_on: subscription.renews_on,
      cycle_amount: subscription.cycle_amount,
      items: subscription.items.order(:kind, :id).map do |item|
        { name: item.name, kind: item.kind, quantity: item.quantity, unit_amount: item.unit_amount }
      end
    }
  end

  def serialize_order(order)
    order.slice(:id, :kind, :status, :items, :months_remaining, :amount, :charge_amount, :payment_method,
                :installments, :inter_pix_payload, :asaas_invoice_url, :created_at)
  end

  # Stripe is where the invoices live; a hiccup there leaves the page with the
  # subscription and without the invoice lists rather than failing it.
  def invoices
    @invoices ||= if Current.account.stripe_customer_id.blank?
                    []
                  else
                    Integrations::Stripe::Client.new.list_invoices(customer_id: Current.account.stripe_customer_id, limit: INVOICE_LIMIT).data
                  end
  rescue Integrations::Stripe::Client::Error => e
    Rails.logger.info("[subscription] invoices of account #{Current.account.id} unavailable: #{e.message}")
    @invoices = []
  end

  # How the tokens are paid, and the deadline to register a card when the AI
  # is on without one.
  def token_payment
    method = Billing::TokenPaymentMethod.new(Current.account)
    { method: Current.account.token_payment_method, card: (method.card_label if Current.account.token_payment_method_card?),
      missing_ai_off_on: (if Current.account.token_payment_method_none?
                            Billing::TokenNoticeMessageBuilder.payment_missing_ai_off_on(Current.account)
                          end) }
  end

  # The token invoices kept since the AI shutoff (TokenInvoice), with the usage
  # report, then the older ones read from Stripe.
  def token_invoices
    recorded = Current.account.token_invoices.order(period: :desc, id: :desc).to_a
    recorded_ids = recorded.map(&:stripe_invoice_id)
    recorded.map { |token_invoice| serialize_token_invoice(token_invoice) } +
      stripe_token_invoices.reject { |invoice| recorded_ids.include?(invoice[:id]) }
  end

  def serialize_token_invoice(token_invoice)
    { id: token_invoice.stripe_invoice_id, period: token_invoice.period, messages: token_invoice.items.sum { |item| item['quantity'].to_i },
      amount: token_invoice.amount, status: token_invoice.status, url: token_invoice.hosted_invoice_url, boleto_url: token_invoice.boleto_url,
      due_on: token_invoice.due_on, ai_off_on: token_invoice.ai_off_on, items: token_invoice.items,
      overdue: token_invoice.status_open? && token_invoice.due_on < Time.current.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date }
  end

  def stripe_token_invoices
    invoices.select { |invoice| metadata_of(invoice)[Integrations::Stripe::Client::BILLING_SOURCE_METADATA_KEY] == TOKEN_INVOICE_SOURCE }
            .map do |invoice|
      period = metadata_of(invoice)[Integrations::Stripe::Client::BILLING_PERIOD_METADATA_KEY]
      { id: invoice.id, period: period.presence || Time.zone.at(invoice.created).strftime('%Y-%m'),
        messages: Array(invoice.lines&.data).sum { |line| line.quantity.to_i },
        amount: invoice.total, status: invoice.status, url: invoice.hosted_invoice_url }
    end
  end

  def open_invoices
    invoices.select { |invoice| invoice.status == 'open' }.map do |invoice|
      { number: invoice.number, amount: invoice.amount_due, due_date: invoice.due_date && Time.zone.at(invoice.due_date).to_date,
        url: invoice.hosted_invoice_url }
    end
  end

  def pending_renewals
    PixRenewal.alerting.where(account: Current.account).order(:due_on).map do |renewal|
      { due_on: renewal.due_on, amount: renewal.amount, status: renewal.status, url: renewal.hosted_invoice_url }
    end
  end

  def pending_orders
    Current.account.upgrade_orders.status_pending.order(:created_at).map { |order| serialize_order(order) }
  end

  def metadata_of(invoice)
    invoice.metadata.respond_to?(:to_h) ? invoice.metadata.to_h.stringify_keys : {}
  end
end
