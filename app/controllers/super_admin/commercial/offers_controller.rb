# Commercial → Ofertas: the commercial team builds an offer for a customer who
# already has an account — add-ons, setup and/or the renewal on another cycle,
# with discounts, courtesies or a free amount — and gets the link the customer
# accepts and pays (Sales::OffersController).
#
# `index` renders the Vue shell; the rest is JSON for it. Amounts always come
# from Sales::CommercialOfferPricing: the screen only sends items, quantities
# and adjustments.
class SuperAdmin::Commercial::OffersController < SuperAdmin::ApplicationController
  RECENT_LIMIT = 50

  rescue_from Integrations::Stripe::Client::Unauthorized do |e|
    render json: { error: "Credencial do Stripe inválida: #{e.message}" }, status: :unauthorized
  end

  rescue_from Integrations::Stripe::Client::ProviderUnavailable do |e|
    render json: { error: "Stripe indisponível: #{e.message}" }, status: :bad_gateway
  end

  rescue_from Sales::CommercialOfferPricing::Error, ActiveRecord::RecordInvalid do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def index; end

  def data
    offers = CommercialOffer.includes(:account, :created_by).order(created_at: :desc).limit(RECENT_LIMIT)
    render json: { offers: offers.map { |offer| serialize(offer) }, validity_days: CommercialOffer::VALIDITY_DAYS }
  end

  def accounts
    term = params[:q].to_s.strip
    scope = Account.joins(:account_subscription).order(:name).limit(20)
    scope = term.match?(/\A\d+\z/) ? scope.where(id: term) : scope.where('accounts.name ILIKE ?', "%#{Account.sanitize_sql_like(term)}%")
    render json: { accounts: scope.map { |account| { id: account.id, name: account.name } } }
  end

  # What the customer has today and what can be sold to them.
  def customer
    account = Account.find(params[:account_id])
    subscription = account.account_subscription
    return render json: { error: 'Esta conta não tem assinatura registrada' }, status: :unprocessable_entity if subscription.nil?

    render json: customer_payload(account, subscription)
  end

  def preview
    render json: Sales::CommercialOfferPricing.new(account: offer_account, by: current_super_admin.name, **offer_lines).perform
  end

  def create
    offer = Sales::CreateCommercialOfferService.new(account: offer_account, created_by: current_super_admin,
                                                    validity_days: params.dig(:offer, :validity_days), **offer_lines).perform
    render json: { offer: serialize(offer) }, status: :created
  end

  def cancel
    offer = CommercialOffer.find(params[:id])
    return render json: { error: 'Só uma oferta enviada pode ser cancelada' }, status: :unprocessable_entity unless offer.status_sent?

    Billing::ManualPayment.remove_asaas!(offer) if offer.asaas_installment_id.present?
    offer.update!(status: :cancelled)
    render json: { offer: serialize(offer) }
  end

  private

  def offer_account
    Account.find(params.require(:offer)[:account_id])
  end

  def offer_lines
    line = [:price_id, :quantity, { adjustment: [:kind, :value, :reason] }]
    permitted = params.require(:offer).permit(recurring: line, one_off: line, renewal: [:billing_cycle, { adjustment: [:kind, :value, :reason] }])
    { recurring: permitted[:recurring].to_a.map(&:to_h), one_off: permitted[:one_off].to_a.map(&:to_h),
      renewal: permitted[:renewal]&.to_h.presence }
  end

  def customer_payload(account, subscription)
    catalog = Billing::UpgradeCatalog.new(billing_cycle: subscription.billing_cycle, held: subscription.held_quantities, internal: true)
    renewal = LicenseRenewal.current_for(account)
    { account: { id: account.id, name: account.name },
      subscription: { billing_cycle: subscription.billing_cycle, payment_method: subscription.payment_method,
                      renews_on: subscription.renews_on, card_recurring: subscription.payment_method_card_recurring?,
                      months_remaining: Billing::UpgradeCalculator.months_remaining(from: Date.current, to: subscription.renews_on),
                      items: subscription.items.where('quantity > 0').map { |item| { name: item.name, quantity: item.quantity } } },
      renewal_due_on: renewal&.due_on || subscription.renews_on,
      catalog: catalog.items.map { |item| item.slice(:stripe_price_id, :name, :kind, :unit_amount) } }
  end

  def serialize(offer)
    { id: offer.id, status: offer.status, account: { id: offer.account_id, name: offer.account.name },
      created_by: offer.created_by&.name, created_at: offer.created_at, expires_at: offer.expires_at, paid_at: offer.paid_at,
      amount: offer.amount, pix_amount: offer.pix_amount, max_installments: offer.max_installments,
      items: offer.items, public_url: offer.public_url }
  end
end
