# The card an older monthly customer who pays by invoice registers from the
# overdue notices (Sales::SubscriptionCardsController), and what saving it
# does: the subscription is charged on that card from then on, and what is open
# on it is charged right away.
#
# The card stays on the subscription, never as the customer's default, which is
# what the tokens are charged on (Billing::TokenPaymentMethod).
class Billing::LegacySubscriptionCard
  # The setup session carries this, and not `account_id`, which would make the
  # card the one of the tokens (Webhooks::Commercial::StripeController).
  METADATA_KEY = 'legacy_subscription_id'.freeze
  TOKEN_PURPOSE = :legacy_subscription_card
  TOKEN_VALIDITY = 15.days

  pattr_initialize [:account!, :client]

  def self.account_for(token)
    Account.find_signed(token, purpose: TOKEN_PURPOSE)
  end

  def url
    token = account.signed_id(purpose: TOKEN_PURPOSE, expires_in: TOKEN_VALIDITY)
    Rails.application.routes.url_helpers.sales_subscription_card_url(token, host: ENV.fetch('FRONTEND_URL', 'http://localhost:3000'))
  end

  # The customer is late on an invoice sent to them, with no card saved since.
  def offered?
    return false unless account.billing_overdue? && account.billing_ladder_track == Billing::DelinquencyLadder::LEGACY_MONTHLY

    charge['collection_method'] == 'send_invoice' && cycle_events('legacy_card_saved').none?
  end

  # The last try to charge the card in this cycle: :paid, :declined or nil.
  def last_charge
    event = cycle_events('legacy_card_charged').last
    event && (event.metadata['paid'] ? :paid : :declined)
  end

  # What saving the card charges: everything open on the subscription.
  def open_invoices
    @open_invoices ||= subscription ? client.open_invoices(subscription_id: subscription.id) : []
  end

  def open_amount
    open_invoices.sum { |invoice| invoice['amount_remaining'] }
  end

  # Nothing to put a card on once the subscription was cancelled in Stripe.
  def available?
    subscription.present?
  end

  def create_session(urls)
    client.create_setup_session(customer_id: account.stripe_customer_id, urls: urls, metadata: { METADATA_KEY => subscription.id })
  end

  # Stripe resends the event: a setup already charged is not charged again.
  def save!(subscription_id:, setup_intent_id:)
    return if account.billing_events.where(event: 'legacy_card_charged').exists?(["metadata->>'setup_intent' = ?", setup_intent_id])

    card = client.retrieve_setup_intent(setup_intent_id)['payment_method']
    client.charge_subscription_on_card(subscription_id, payment_method_id: card)
    record('legacy_card_saved', setup_intent: setup_intent_id, subscription_id: subscription_id)
    charge_open_invoices(subscription_id, card, setup_intent_id)
  end

  private

  # The late subscription (the one with something open) goes first.
  def subscription
    @subscription ||= begin
      live = Billing::LegacyMonthlySubscription.for_account(account, client: client).select { |item| Billing::LegacyMonthlySubscription.live?(item) }
      live.find { |item| item.status.in?(%w[past_due unpaid]) } || live.first
    end
  end

  def charge_open_invoices(subscription_id, card, setup_intent_id)
    charged = client.open_invoices(subscription_id: subscription_id).map { |invoice| client.charge_invoice(invoice['id'], payment_method_id: card) }
    record('legacy_card_charged', setup_intent: setup_intent_id, invoice_ids: charged.pluck('id'),
                                  paid: charged.all? { |invoice| invoice['status'] == 'paid' })
    paid = charged.reverse.find { |invoice| invoice['status'] == 'paid' }
    Billing::DelinquencyLadder.new(account).settle!(invoice: paid) if paid
  end

  def charge
    account.billing_events.where(event: 'payment_failed').order(:id).last&.metadata || {}
  end

  def cycle_events(event)
    account.billing_events.where(event: event, created_at: account.billing_overdue_since..).order(:id)
  end

  def record(event, **metadata)
    account.billing_events.create!(event: event, metadata: metadata)
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
