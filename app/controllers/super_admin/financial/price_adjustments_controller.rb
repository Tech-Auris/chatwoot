# Financeiro → Reajuste do mensal: schedules a raise of a monthly plan, with the
# preview per customer, and keeps the history of every raise and its e-mails.
# The e-mails and the Stripe changes are made by Billing::PriceAdjustmentJob.
class SuperAdmin::Financial::PriceAdjustmentsController < SuperAdmin::ApplicationController
  rescue_from Integrations::Stripe::Client::Unauthorized do |e|
    render json: { error: "Credencial do Stripe inválida: #{e.message}" }, status: :unauthorized
  end

  rescue_from Integrations::Stripe::Client::InvalidRequest, Billing::PriceAdjustmentScheduler::Invalid do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  rescue_from Integrations::Stripe::Client::ProviderUnavailable do |e|
    render json: { error: "Stripe indisponível: #{e.message}" }, status: :bad_gateway
  end

  before_action :ensure_configured, only: [:data, :preview, :create]

  def index; end

  def data
    render json: {
      products: monthly_products,
      earliest_effective_on: PriceAdjustment.earliest_effective_on,
      notice_days: PriceAdjustment::NOTICE_DAYS,
      history: PriceAdjustment.includes(:created_by, items: :account).order(created_at: :desc).limit(50).map { |a| serialize(a) }
    }
  end

  def preview
    preview = Billing::PriceAdjustmentPreview.new(
      product_id: params.require(:stripe_product_id), old_unit_amount: params.require(:old_unit_amount).to_i,
      new_unit_amount: params.require(:new_unit_amount).to_i, client: client
    )

    render json: { rows: preview.rows, unlinked_count: preview.unlinked_count }
  end

  def create
    adjustment = Billing::PriceAdjustmentScheduler.new(
      attributes: adjustment_params.to_h.symbolize_keys, overrides: overrides, user: current_super_admin, client: client
    ).perform

    render json: { adjustment: serialize(adjustment.reload) }, status: :created
  end

  # Free while nobody was told. Once the e-mails went out it takes an explicit
  # confirmation, and the customers are not written to again.
  def cancel
    adjustment = PriceAdjustment.find(params[:id])
    return render json: { error: 'Este reajuste não pode mais ser cancelado.' }, status: :unprocessable_entity unless cancellable?(adjustment)

    if adjustment.status_notified? && !ActiveModel::Type::Boolean.new.cast(params[:confirm])
      return render json: { error: 'Os clientes já foram avisados. Confirme o cancelamento.', confirm: true }, status: :conflict
    end

    adjustment.update!(status: :cancelled, cancelled_at: Time.current)
    render json: { adjustment: serialize(adjustment) }
  end

  private

  def cancellable?(adjustment)
    adjustment.status_scheduled? || adjustment.status_notified?
  end

  def adjustment_params
    params.permit(:stripe_product_id, :product_name, :old_unit_amount, :new_unit_amount, :currency, :effective_on)
  end

  # { subscription id => { excluded, new_amount, stripe_subscription_item_id } }
  def overrides
    params.fetch(:overrides, {}).permit!.to_h
  end

  # Products whose current table price bills monthly: those are the plans and
  # add-ons a raise can apply to.
  def monthly_products
    client.list_products(active: true).data.filter_map do |product|
      price = product.default_price
      next unless price.is_a?(Stripe::Price) && price.recurring&.interval == 'month'

      { id: product.id, name: product.name, unit_amount: price.unit_amount, currency: price.currency }
    end
  end

  def serialize(adjustment)
    adjustment.as_json(except: [:updated_at]).merge(
      created_by_name: adjustment.created_by&.name,
      items: adjustment.items.sort_by { |item| item.account.name.to_s }.map { |item| serialize_item(item) }
    )
  end

  def serialize_item(item)
    item.as_json(only: [:id, :account_id, :stripe_subscription_id, :quantity, :old_amount, :new_amount, :status,
                        :emailed_at, :recipients, :applied_at, :error])
        .merge(account_name: item.account.name)
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  def ensure_configured
    return if client.configured?

    render json: { error: 'Stripe não está configurado. Salve a Stripe Secret Key em Settings → Stripe.' },
           status: :unprocessable_entity
  end
end
