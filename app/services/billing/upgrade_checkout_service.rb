# Prices and opens an upgrade bought on Settings → Minha assinatura.
#
#   * Recurring add-ons for a customer whose card Stripe charges every month
#     (monthly plan or recurring card) join that subscription right away and
#     are charged with it — nothing else to pay.
#   * Everything else is paid now: PIX à vista on Banco Inter, or card on
#     AsaaS in up to `max_installments` interest-free parcels. The webhooks of
#     each provider confirm it (Billing::RegisterUpgradeService).
#
# Amounts come from the Stripe catalogue and the calculator, never from the
# browser: the request only says which prices and how many.
class Billing::UpgradeCheckoutService
  class Error < StandardError; end

  def initialize(account:, kind:, lines:, **options)
    @account = account
    @kind = kind.to_s
    @lines = Array(lines)
    @user = options[:user]
    @payment_method = options[:payment_method].to_s
    @installments = options[:installments].to_i
    @catalog = options[:catalog]
  end

  # What the customer would pay, before choosing how.
  def preview
    @preview ||= begin
      raise Error, 'Assinatura não encontrada. Fale com o comercial.' if subscription.nil?

      calculation.merge(items: items, stripe_recurring: stripe_path?, renews_on: subscription.renews_on)
    end
  end

  def perform
    preview
    order = account.upgrade_orders.create!(
      user: user, kind: kind, items: items.map(&:stringify_keys), months_remaining: preview[:months_remaining], amount: preview[:amount],
      pix_discount_percent: chosen_method == 'pix' ? preview[:pix_discount_percent] : 0,
      charge_amount: chosen_method == 'pix' ? preview[:pix_amount] : preview[:amount],
      payment_method: chosen_method, installments: chosen_installments
    )
    open_payment!(order)
    order
  end

  private

  attr_reader :account, :kind, :lines, :user, :payment_method, :installments

  def subscription
    account.account_subscription
  end

  def stripe_path?
    kind == 'recurring' && subscription.stripe_recurring?
  end

  def calculation
    return Billing::UpgradeCalculator.one_off(lines: calculator_lines) if kind == 'one_off'

    # On the Stripe card the add-on is charged month by month with the
    # subscription, so what the customer is shown is the monthly addition.
    months = stripe_path? ? 1 : Billing::UpgradeCalculator.months_remaining(from: Date.current, to: subscription.renews_on)
    Billing::UpgradeCalculator.recurring(lines: calculator_lines, billing_cycle: subscription.billing_cycle, months: months)
  end

  def calculator_lines
    items.map { |item| { unit_amount: item[:unit_amount], quantity: item[:quantity] } }
  end

  def items
    @items ||= begin
      raise Error, 'Escolha ao menos um item' if lines.empty?

      lines.map { |line| item_for(line) }
    end
  end

  def item_for(line)
    quantity = line[:quantity].to_i
    catalog_item = catalog.find(line[:price_id])
    raise Error, 'Item indisponível para contratação' if catalog_item.nil? || catalog_item[:kind] != kind
    raise Error, 'Quantidade inválida' unless quantity.positive?

    catalog_item.except(:kind, :tiers, :tiers_mode).merge(quantity: quantity, unit_amount: unit_amount_for(catalog_item, quantity))
  end

  # A price by tiers costs what the units bought add on top of the ones the
  # customer already holds.
  def unit_amount_for(catalog_item, quantity)
    return catalog_item[:unit_amount] if catalog_item[:tiers].blank?

    Billing::TieredPrice.unit_amount(tiers: catalog_item[:tiers], mode: catalog_item[:tiers_mode],
                                     held: held_quantities.fetch(catalog_item[:stripe_product_id], 0), quantity: quantity)
  end

  def held_quantities
    @held_quantities ||= subscription.held_quantities
  end

  def catalog
    @catalog ||= Billing::UpgradeCatalog.new(billing_cycle: subscription.billing_cycle, held: held_quantities)
  end

  def chosen_method
    return 'stripe' if stripe_path?
    raise Error, 'Escolha PIX ou cartão' unless %w[pix card].include?(payment_method)

    payment_method
  end

  def chosen_installments
    return 1 unless chosen_method == 'card'
    raise Error, "Parcele em até #{preview[:max_installments]}x" unless installments.between?(1, preview[:max_installments])

    installments
  end

  def open_payment!(order)
    case order.payment_method
    when 'stripe' then Billing::RegisterUpgradeService.new(order: order, paid_via: 'stripe').perform
    when 'pix'
      manual_payment.open_pix!(order, txid_prefix: 'aurisupg', description: "Upgrade Auris · #{order.summary}",
                                      expires_in: UpgradeOrder::EXPIRATION)
    else manual_payment.open_asaas!(order, description: "Upgrade Auris · #{order.summary}")
    end
  rescue Billing::ManualPayment::Error => e
    raise Error, e.message
  rescue Integrations::Inter::Client::Error, Integrations::Asaas::Client::Error, Integrations::Stripe::Client::Error => e
    order.update!(status: :cancelled)
    raise Error, "Não foi possível abrir o pagamento: #{e.message}"
  end

  def manual_payment
    Billing::ManualPayment.new(account: account)
  end
end
