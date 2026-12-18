# A license renewal (LicenseRenewal) was paid — by the Inter or AsaaS webhook,
# the Stripe checkout of the recurring card, or by hand on Super Admin. Runs
# once per period; a repeated webhook finds it paid and stops.
#
#   * Stripe stays the record of what was billed: a PIX or AsaaS payment is an
#     invoice paid out of band (the one already issued, or a new one);
#   * the period is paid and the next one opens on the same date one cycle
#     later — except for the recurring card, which Stripe renews from now on;
#   * an account on the delinquency ladder for this period comes back;
#   * the customer gets the confirmation and the deal's ClickUp task a comment.
class Billing::RegisterRenewalPaymentService
  # `stripe_subscription_id`: the subscription the recurring card checkout
  # created, which charges the customer from now on.
  def initialize(renewal:, paid_via:, client: nil, stripe_subscription_id: nil)
    @renewal = renewal
    @paid_via = paid_via.to_s
    @client = client
    @stripe_subscription_id = stripe_subscription_id
  end

  def perform # rubocop:disable Metrics/AbcSize
    paid = renewal.with_lock do
      next false unless renewal.open?

      settle_in_stripe unless paid_via == 'stripe'
      renewal.update!(status: :paid, paid_via: paid_via, paid_at: Time.current)
      follow_payment_method
      unless recurring_card?
        Billing::LicenseRenewalService.open_period(account: account, from: renewal.due_on, quote: renewal.sales_quote,
                                                   cycle: renewal[:billing_cycle].presence)
      end
      account.billing_events.create!(event: 'renewal_paid', sales_quote: renewal.sales_quote,
                                     metadata: { license_renewal_id: renewal.id, paid_via: paid_via, amount: charge_amount })
      true
    end
    after_payment if paid
    renewal
  end

  private

  attr_reader :renewal, :paid_via, :stripe_subscription_id

  def account
    renewal.account
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  def recurring_card?
    renewal.payment_method == 'card_recurring'
  end

  def charge_amount
    Billing::RenewalPricing.new(renewal).charge_for(renewal.payment_method || 'pix')
  end

  def settle_in_stripe # rubocop:disable Metrics/AbcSize
    return client.pay_invoice_out_of_band(renewal.stripe_invoice_id, paid_via: paid_via) if renewal.stripe_invoice_id.present?
    # A renewal given as a courtesy (a commercial offer) has no money to record.
    return if charge_amount.zero?
    return Rails.logger.info("[renewal] period #{renewal.id} paid without a Stripe customer") if account.stripe_customer_id.blank?

    invoice = client.create_invoice(
      customer_id: account.stripe_customer_id,
      items: [{ description: "#{BrandName.current} — renovação #{renewal.due_on.strftime('%m/%Y')}", unit_amount: charge_amount, quantity: 1 }],
      days_until_due: 1,
      description: Sales::ContractClickupComment::PAYMENT_LABELS[renewal.payment_method],
      metadata: { license_renewal_id: renewal.id }
    )
    client.pay_invoice_out_of_band(invoice.id, paid_via: paid_via)
    renewal.update!(stripe_invoice_id: invoice.id)
  end

  # The subscription follows how the customer paid this time; the recurring
  # card keeps the Stripe subscription that charges it from now on.
  def follow_payment_method
    subscription = account.account_subscription
    return if subscription.nil? || renewal.payment_method.blank?

    subscription.update!(payment_method: renewal.payment_method,
                         stripe_subscription_id: stripe_subscription_id || subscription.stripe_subscription_id)
  end

  def after_payment
    Billing::DelinquencyLadder.new(account).settle!(invoice: { 'id' => "license_renewal_#{renewal.id}" }, sales_quote: renewal.sales_quote)
    Billing::RenewalNoticeJob.perform_later(account.id, 'renewal_paid', renewal.due_on.iso8601, renewal.id)
    Billing::RenewalClickupCommentJob.perform_later(renewal.id)
  end
end
