# Registers the semiannual or annual subscription of a customer who was never
# sold through a proposal (hired before the hiring area), so the renewal page,
# the notices and the delinquency ladder take over from the informed due date
# (Super Admin → Financeiro → Renovações → "Cadastrar assinatura").
#
# Everything is written in one transaction: the AccountSubscription with its
# lines, the open LicenseRenewal and the negotiated amount, when there is one.
# The renewal is charged at the list price in force (Billing::RenewalPricing);
# the amount typed on a line only counts when its product has no price for the
# cycle.
#
# A subscription Stripe still renews by itself blocks the registration, or the
# customer would be charged twice. Nothing is cancelled in Stripe from here.
class Billing::RegisterLegacySubscriptionService
  class Invalid < StandardError; end

  BILLING_CYCLES = %w[semiannual annual].freeze
  PAYMENT_METHODS = %w[pix card boleto].freeze
  # `past_due` too: Stripe is still retrying the charge and renews after it.
  RENEWING_STATUSES = %w[active trialing past_due].freeze

  # `items`: [{ name:, kind:, stripe_product_id:, quantity:, unit_amount: }], in cents.
  pattr_initialize [:account!, :billing_cycle!, :due_on!, :payment_method!, :items!, :user!, :amount_override, :override_reason, :client]

  def self.renewing_by_itself?(subscription)
    RENEWING_STATUSES.include?(subscription.status) && !subscription.cancel_at_period_end && subscription.cancel_at.blank?
  end

  # What the screen shows before the confirmation.
  def preview
    validate!
    { lines: pricing.lines.map(&:to_h), list_total: pricing.list_total, total: amount_override || pricing.list_total,
      days_left: days_left, late_notices: days_left < LicenseRenewal::ALERT_WINDOW_DAYS }
  end

  def perform
    validate!
    lines = priced_items

    account.with_lock do
      ensure_not_registered!
      create_subscription!(lines)
      renewal = open_period!
      record(renewal)
      adjust_amount(renewal) if amount_override
      renewal
    end
  end

  private

  def validate!
    ensure_not_registered!
    validate_fields!
    validate_items!
    validate_override!
    ensure_not_renewed_by_stripe!
    ensure_priced!
  end

  def ensure_not_registered!
    raise Invalid, 'Esta conta já tem assinatura cadastrada.' if AccountSubscription.exists?(account_id: account.id)
    raise Invalid, 'Esta conta já tem uma renovação em aberto.' if LicenseRenewal.open_periods.exists?(account_id: account.id)
  end

  def validate_fields!
    raise Invalid, 'Conta sem cliente do Stripe vinculado. Vincule em Financeiro → Vínculos.' if account.stripe_customer_id.blank?
    raise Invalid, 'Escolha o ciclo: semestral ou anual.' unless BILLING_CYCLES.include?(billing_cycle)
    raise Invalid, 'Escolha a forma de pagamento.' unless PAYMENT_METHODS.include?(payment_method)
    raise Invalid, 'Informe o próximo vencimento.' if due_on.blank?
    # On the due date the 07:00 job turns the AI off, with no notice sent.
    raise Invalid, 'O próximo vencimento precisa ser uma data futura.' unless days_left.positive?
  end

  def validate_items!
    raise Invalid, 'Inclua o plano do cliente.' if items.empty?
    raise Invalid, 'Escolha o produto de cada linha.' if items.any? { |item| item[:name].blank? }
    raise Invalid, 'A quantidade de cada linha precisa ser pelo menos 1.' unless items.all? { |item| item[:quantity].to_i.positive? }
  end

  def validate_override!
    return if amount_override.nil?
    raise Invalid, 'O valor negociado precisa ser maior que zero.' unless amount_override.positive?
    raise Invalid, 'Informe o motivo do valor negociado.' if override_reason.blank?
  end

  def ensure_not_renewed_by_stripe!
    return if client.list_subscriptions(customer_id: account.stripe_customer_id).none? { |subscription| self.class.renewing_by_itself?(subscription) }

    raise Invalid, 'O Stripe ainda renova a assinatura deste cliente sozinho. Agende o cancelamento dela no Stripe ' \
                   '(no fim do período) antes de cadastrar, para não cobrar em dobro.'
  end

  def ensure_priced!
    unpriced = pricing.lines.find { |line| !line.amount.positive? }
    raise Invalid, "Informe o preço de #{unpriced.name}: não há preço de tabela para este ciclo." if unpriced
  end

  def days_left
    (due_on - LicenseRenewal.today).to_i
  end

  # The period as it will be opened, not saved: the renewal prices itself from
  # the lines of the account's subscription.
  def pricing
    @pricing ||= begin
      draft = Account.find(account.id)
      draft.build_account_subscription(billing_cycle: billing_cycle).items.build(items.map { |item| item_attributes(item) })
      Billing::RenewalPricing.new(LicenseRenewal.new(account: draft, due_on: due_on), client: client)
    end
  end

  def item_attributes(item)
    item.slice(:name, :stripe_product_id)
        .merge(kind: item[:kind] == 'plan' ? 'plan' : 'addon', quantity: item[:quantity].to_i, unit_amount: item[:unit_amount].to_i)
  end

  # Each line is kept at today's list price.
  def priced_items
    items.zip(pricing.lines).map do |item, line|
      item_attributes(item).merge(unit_amount: (line.amount.to_r / line.quantity).round)
    end
  end

  def create_subscription!(lines)
    subscription = account.create_account_subscription!(billing_cycle: billing_cycle, payment_method: payment_method,
                                                        cycle_started_on: due_on - cycle_months.months)
    subscription.items.create!(lines)
  end

  def open_period!
    renewal = Billing::LicenseRenewalService.open_period(account: account, from: due_on - cycle_months.months)
    # Counting the cycle back and forth loses days at the end of a month
    # (31/08 → 28/02 → 28/08).
    renewal.update!(due_on: due_on)
    renewal
  end

  def cycle_months
    LicenseRenewal.months_for(billing_cycle)
  end

  def adjust_amount(renewal)
    Billing::LicenseRenewalService.new(renewal: renewal, client: client).adjust_amount!(amount: amount_override, reason: override_reason)
  end

  def record(renewal)
    account.billing_events.create!(event: 'renewal_subscription_registered',
                                   metadata: { license_renewal_id: renewal.id, user_id: user.id, user_name: user.name,
                                               billing_cycle: billing_cycle, due_on: due_on.iso8601, payment_method: payment_method })
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
