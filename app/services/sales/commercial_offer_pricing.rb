# What a commercial offer (CommercialOffer) costs, computed on the server from
# what the Super Admin screen sends: which prices and how many, the new cycle
# of the renewal and the adjustment of each item — never an amount.
#
#   * recurring add-ons: priced exactly like the upgrade of Minha assinatura
#     (Billing::UpgradeCheckoutService#preview — up to the renewal, with the
#     proportional PIX discount and as many parcels as months left);
#   * one-off services (setup): list price, no PIX discount, parcels of at
#     least R$ 500 and at most 12 of them;
#   * the renewal on another cycle: the list price of the new cycle for what
#     the customer holds plus the add-ons of the offer (Billing::RenewalPricing),
#     with the PIX discount of that cycle and as many parcels as its months.
#
# An adjustment (`percent`, `amount` off, `free` or a `custom` final amount)
# changes what the item costs in this link only, and needs a reason. The card
# takes up to the fewest parcels any charged block allows.
class Sales::CommercialOfferPricing
  class Error < StandardError; end

  ADJUSTMENT_KINDS = %w[percent amount free custom].freeze
  RENEWAL_CYCLES = %w[semiannual annual].freeze
  CYCLE_LABELS = { 'monthly' => 'Mensal', 'semiannual' => 'Semestral', 'annual' => 'Anual' }.freeze

  # `recurring` / `one_off`: [{ price_id:, quantity:, adjustment: }];
  # `renewal`: { billing_cycle:, adjustment: } or nil; `by`: who adjusts.
  def initialize(account:, by: nil, catalog: nil, client: nil, **lines)
    @account = account
    @recurring = Array(lines[:recurring]).map { |line| line.to_h.with_indifferent_access }
    @one_off = Array(lines[:one_off]).map { |line| line.to_h.with_indifferent_access }
    @renewal = lines[:renewal].presence && lines[:renewal].to_h.with_indifferent_access
    @by = by
    @catalog = catalog
    @client = client
  end

  def perform
    @perform ||= begin
      validate!
      items = []
      blocks = {}
      add_recurring(items, blocks) if recurring.any?
      add_one_off(items, blocks) if one_off.any?
      add_renewal(items, blocks) if renewal
      totals(items, blocks)
    end
  rescue Billing::UpgradeCheckoutService::Error => e
    raise Error, e.message
  end

  private

  attr_reader :account, :recurring, :one_off, :renewal, :by

  def subscription
    account.account_subscription
  end

  def validate!
    raise Error, 'Esta conta não tem assinatura registrada' if subscription.nil?
    raise Error, 'Inclua ao menos um item na oferta' if recurring.empty? && one_off.empty? && renewal.nil?
    raise Error, 'Cliente no cartão recorrente: adicionais e renovação seguem pelo Stripe' if card_recurring_conflict?
  end

  # The recurring card pays add-ons and renewals month by month in Stripe.
  def card_recurring_conflict?
    subscription.payment_method_card_recurring? && (recurring.any? || renewal.present?)
  end

  def add_recurring(items, blocks)
    preview = preview_for('recurring', recurring)
    months = preview[:months_remaining]
    lines = preview[:items].zip(recurring).map do |item, line|
      item_for('recurring', item, recurring_list_amount(item, months), line[:adjustment])
    end
    amount = preview[:amount] - lines.sum { |line| line[:list_amount] - line[:amount] }
    items.concat(lines)
    blocks['recurring'] = { amount: amount, pix_amount: recurring_pix_amount(amount, months), max_installments: preview[:max_installments],
                            months_remaining: months, renews_on: subscription.renews_on.iso8601 }
  end

  def recurring_list_amount(item, months)
    Billing::UpgradeCalculator.recurring(lines: [item.slice(:unit_amount, :quantity)], billing_cycle: subscription.billing_cycle,
                                         months: months)[:amount]
  end

  # The PIX discount proportional to the months left, as the upgrade does.
  def recurring_pix_amount(amount, months)
    percent = Rational(Sales::CheckoutService.pix_discount_for(subscription.billing_cycle) * months, subscription.cycle_months)
    amount - (amount * percent / 100).round
  end

  def add_one_off(items, blocks)
    preview = preview_for('one_off', one_off)
    lines = preview[:items].zip(one_off).map do |item, line|
      item_for('one_off', item, item[:unit_amount] * item[:quantity], line[:adjustment])
    end
    amount = lines.sum { |line| line[:amount] }
    items.concat(lines)
    blocks['one_off'] =
      { amount: amount, pix_amount: amount,
        max_installments: Billing::UpgradeCalculator.one_off(lines: [{ unit_amount: amount, quantity: 1 }])[:max_installments] }
  end

  def preview_for(kind, lines)
    Billing::UpgradeCheckoutService.new(account: account, kind: kind, catalog: catalog,
                                        lines: lines.map { |line| { price_id: line[:price_id], quantity: line[:quantity] } }).preview
  end

  def add_renewal(items, blocks)
    cycle = renewal[:billing_cycle].to_s
    raise Error, 'Renovação: escolha o ciclo semestral ou anual' unless RENEWAL_CYCLES.include?(cycle)

    due_on = renewal_due_on
    list = renewal_list_amount(cycle, due_on, items)
    item = item_for('renewal', { name: "Renovação #{CYCLE_LABELS[cycle]} a partir de #{I18n.l(due_on, format: '%d/%m/%Y')}", quantity: 1,
                                 unit_amount: list }, list, renewal[:adjustment]).merge(billing_cycle: cycle)
    items << item
    amount = item[:amount]
    blocks['renewal'] = { amount: amount, pix_amount: amount - ((amount * Sales::CheckoutService.pix_discount_for(cycle)) / 100.0).round,
                          max_installments: Sales::CheckoutService.installments_for(cycle), billing_cycle: cycle, due_on: due_on.iso8601 }
  end

  # The open period's due date; a monthly customer, who has none, renews on
  # the next charge of the month.
  def renewal_due_on
    LicenseRenewal.current_for(account)&.due_on || subscription.renews_on
  end

  def renewal_list_amount(cycle, due_on, items)
    extra = items.select { |item| item[:kind] == 'recurring' }
                 .map { |item| item.slice(:stripe_product_id, :name, :quantity, :unit_amount) }
    period = LicenseRenewal.new(account: account, billing_cycle: cycle, due_on: due_on, amount: 0)
    Billing::RenewalPricing.new(period, client: client, extra_items: extra).list_total
  end

  def item_for(kind, item, list_amount, adjustment)
    adjustment = adjustment.presence && adjustment.to_h.with_indifferent_access
    final = adjustment ? adjusted(list_amount, adjustment) : list_amount
    item.slice(:stripe_product_id, :stripe_price_id, :name, :quantity, :unit_amount)
        .merge(kind: kind, list_amount: list_amount, amount: final, adjustment: adjustment && record_of(adjustment))
  end

  def adjusted(list_amount, adjustment)
    validate_adjustment!(adjustment)
    kind = adjustment[:kind].to_s
    value = adjustment[:value].to_d
    amount = case kind
             when 'percent' then list_amount - (list_amount * value / 100).round
             when 'amount' then list_amount - value.round
             when 'free' then 0
             else value.round
             end
    [amount.to_i, 0].max
  end

  def validate_adjustment!(adjustment)
    kind = adjustment[:kind].to_s
    value = adjustment[:value].to_d
    raise Error, 'Ajuste desconhecido' unless ADJUSTMENT_KINDS.include?(kind)
    raise Error, 'Informe o motivo de cada desconto, cortesia ou valor livre' if adjustment[:reason].to_s.strip.blank?
    raise Error, 'Valor do ajuste inválido' if value.negative? || (kind == 'percent' && value > 100)
  end

  def record_of(adjustment)
    { kind: adjustment[:kind].to_s, value: adjustment[:kind].to_s == 'free' ? nil : adjustment[:value].to_d.to_f,
      reason: adjustment[:reason].to_s.strip, by: by, at: Time.current.iso8601 }
  end

  def totals(items, blocks)
    charged = blocks.values.select { |block| block[:amount].positive? }
    { items: items, blocks: blocks, amount: blocks.values.sum { |block| block[:amount] },
      pix_amount: blocks.values.sum { |block| block[:pix_amount] },
      max_installments: charged.pluck(:max_installments).min || 1 }
  end

  def catalog
    @catalog ||= Billing::UpgradeCatalog.new(billing_cycle: subscription.billing_cycle, held: subscription.held_quantities,
                                             client: client, internal: true)
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
