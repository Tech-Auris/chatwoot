# "Cadastrar assinatura" on Super Admin → Financeiro → Renovações: the
# semiannual and annual customers hired before the proposals enter the renewals
# here, from the subscription they had in Stripe
# (Billing::RegisterLegacySubscriptionService).
class SuperAdmin::Financial::RenewalRegistrationsController < SuperAdmin::ApplicationController
  rescue_from Integrations::Stripe::Client::Unauthorized do |e|
    render json: { error: "Credencial do Stripe inválida: #{e.message}" }, status: :unauthorized
  end

  rescue_from Integrations::Stripe::Client::ProviderUnavailable do |e|
    render json: { error: "Stripe indisponível: #{e.message}" }, status: :bad_gateway
  end

  rescue_from Integrations::Stripe::Client::InvalidRequest, Billing::RegisterLegacySubscriptionService::Invalid do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # Who can be registered, and the products a line can be.
  def options
    render json: { accounts: registrable_accounts, products: products }
  end

  def suggestion
    render json: { suggestion: Billing::LegacySubscriptionSuggestion.new(account: account, client: client).perform }
  end

  def preview
    render json: { preview: service.preview }
  end

  def create
    renewal = service.perform

    render json: { renewal: { id: renewal.id, due_on: renewal.due_on } }, status: :created
  end

  private

  def registrable_accounts
    Account.where.not(stripe_customer_id: nil).where.missing(:account_subscription)
           .where.not(id: LicenseRenewal.open_periods.select(:account_id))
           .order(:name).pluck(:id, :name).map { |id, name| { id: id, name: name } }
  end

  def products
    client.list_products(active: true).data.map do |product|
      { id: product.id, name: product.name, kind: product.metadata&.[]('auris_category') == 'plan' ? 'plan' : 'addon' }
    end
  end

  def service
    Billing::RegisterLegacySubscriptionService.new(
      account: account, user: current_super_admin, client: client,
      billing_cycle: params[:billing_cycle], payment_method: params[:payment_method],
      due_on: params[:due_on].presence&.to_date, items: items,
      amount_override: params[:amount_override].presence&.to_i, override_reason: params[:override_reason]
    )
  rescue Date::Error
    raise Billing::RegisterLegacySubscriptionService::Invalid, 'Data de vencimento inválida.'
  end

  def items
    params.permit(items: [:name, :kind, :stripe_product_id, :quantity, :unit_amount])
          .fetch(:items, []).map { |item| item.to_h.symbolize_keys }
  end

  def account
    @account ||= Account.find(params[:account_id])
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
