# A commercial offer (CommercialOffer) was paid — by the Inter or AsaaS
# webhook, or by accepting the terms of an offer given away in full
# (`courtesy`). Runs once per offer; a repeated webhook finds it paid and
# stops. Money received wins over an offer that already expired.
#
# The offer goes through the paths each of its parts already has, so the
# release, the limits and Stripe behave as they do on their own:
#
#   * recurring add-ons and one-off services become an UpgradeOrder each
#     (Billing::RegisterUpgradeService). The order's items keep the list price
#     (`unit_amount`), which is what joins the Stripe subscription and the next
#     renewals; only what the link charged (`charge_amount`) carries the
#     discount.
#   * the renewal is the period due on the offer's date (an open one, or a new
#     one for a monthly customer), on the new cycle and at the offer's amount,
#     paid now (Billing::RegisterRenewalPaymentService). The next period opens
#     from its due date, so the new cycle only starts then. A monthly customer
#     moving to a long cycle has the Stripe subscription end on that date, so
#     the month and the new period are never charged together.
class Sales::RegisterCommercialOfferPaymentService
  LIVE_SUBSCRIPTION_STATUSES = Billing::RegisterUpgradeService::LIVE_SUBSCRIPTION_STATUSES

  def initialize(offer:, paid_via:, client: nil)
    @offer = offer
    @paid_via = paid_via.to_s
    @client = client
  end

  def perform
    offer.with_lock do
      next if offer.status_paid?

      # First, so a failure leaves nothing half done and the webhook retries.
      end_monthly_subscription if offer.block('renewal') && subscription.billing_cycle_monthly?
      register_order('recurring')
      register_order('one_off')
      register_renewal
      mark_paid
    end
    offer
  end

  private

  attr_reader :offer, :paid_via

  def account
    offer.account
  end

  def subscription
    account.account_subscription
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  # What the customer paid with decides the amounts: a PIX that arrives after
  # the customer switched to the card still pays the PIX price.
  def method
    return 'pix' if paid_via == 'inter'
    return 'card' if paid_via == 'asaas'

    offer.payment_method || 'pix'
  end

  def mark_paid
    offer.update!(status: :paid, paid_at: Time.current, paid_via: paid_via)
    account.billing_events.create!(event: 'offer_paid', metadata: { commercial_offer_id: offer.id, paid_via: paid_via,
                                                                    amount: offer.charge_for(method) })
  end

  def register_order(kind)
    block = offer.block(kind)
    return if block.nil?

    order = offer.upgrade_orders.create!(
      account: account, kind: kind, months_remaining: block['months_remaining'], amount: block['amount'],
      items: offer.items_of(kind).map { |item| item.slice('stripe_product_id', 'stripe_price_id', 'name', 'quantity', 'unit_amount') },
      pix_discount_percent: method == 'pix' ? pix_percent(block) : 0, charge_amount: charge(block),
      payment_method: method, installments: method == 'card' ? offer.installments : 1
    )
    Billing::RegisterUpgradeService.new(order: order, paid_via: paid_via, client: client).perform
  end

  def register_renewal
    block = offer.block('renewal')
    return if block.nil?

    renewal = renewal_period(Date.parse(block['due_on']))
    Billing::LicenseRenewalService.new(renewal: renewal, client: client)
                                  .adjust_amount!(amount: block['amount'], reason: "Oferta comercial ##{offer.id}")
    renewal.update!(billing_cycle: block['billing_cycle'], amount: block['amount'], payment_method: method,
                    terms_accepted_at: offer.terms_accepted_at)
    Billing::RegisterRenewalPaymentService.new(renewal: renewal, paid_via: paid_via, client: client).perform
  end

  def renewal_period(due_on)
    LicenseRenewal.open_periods.find_by(account: account, due_on: due_on) ||
      LicenseRenewal.create!(account: account, sales_quote: subscription.sales_quote, due_on: due_on, amount: 0, status: :pending)
  end

  def end_monthly_subscription
    stripe_subscription = find_stripe_subscription
    return Rails.logger.info("[offer] #{offer.id}: monthly customer without a live Stripe subscription") if stripe_subscription.nil?

    due_on = Date.parse(offer.block('renewal')['due_on'])
    client.update_subscription(stripe_subscription['id'],
                               { cancel_at: due_on.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).beginning_of_day.to_i,
                                 proration_behavior: 'none' })
  end

  def find_stripe_subscription
    return client.retrieve_subscription(subscription.stripe_subscription_id) if subscription.stripe_subscription_id.present?
    return if account.stripe_customer_id.blank?

    client.list_subscriptions(customer_id: account.stripe_customer_id).find { |candidate| LIVE_SUBSCRIPTION_STATUSES.include?(candidate['status']) }
  end

  def charge(block)
    method == 'pix' ? block['pix_amount'] : block['amount']
  end

  def pix_percent(block)
    return 0 if block['amount'].zero?

    ((block['amount'] - block['pix_amount']) * 100.0 / block['amount']).round(2)
  end
end
