# Settings → Minha assinatura: what the customer has contracted, their token
# usage, what is pending, and the self-service upgrade.
class Api::V1::Accounts::SubscriptionsController < Api::V1::Accounts::BaseController
  INVOICE_LIMIT = 50
  TOKEN_INVOICE_SOURCE = 'token_batch'.freeze

  before_action :check_authorization

  rescue_from Billing::UpgradeCheckoutService::Error do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    render json: {
      subscription: subscription && serialize_subscription,
      token_invoices: token_invoices,
      pending: { invoices: open_invoices, renewals: pending_renewals, orders: pending_orders }
    }
  end

  def catalog
    return render json: { items: [] } if subscription.nil?

    render json: { items: Billing::UpgradeCatalog.new(billing_cycle: subscription.billing_cycle).items }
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

  def token_invoices
    invoices.select { |invoice| metadata_of(invoice)[Integrations::Stripe::Client::BILLING_SOURCE_METADATA_KEY] == TOKEN_INVOICE_SOURCE }
            .map do |invoice|
      period = metadata_of(invoice)[Integrations::Stripe::Client::BILLING_PERIOD_METADATA_KEY]
      { period: period.presence || Time.zone.at(invoice.created).strftime('%Y-%m'),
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
