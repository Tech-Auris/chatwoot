# Stripe telling us a sale was paid, or a card was saved for the token charges,
# and — for the subscriptions on the card — when a charge fails or is paid
# (the delinquency ladder, Billing::DelinquencyLadder). A token invoice paid or
# voided moves its own ladder (Billing::TokenInvoiceLadder).
#
# This is the only place that learns about a payment on its own. Without it, a
# customer who pays and closes the tab before the redirect would have the money
# taken and nothing recorded here.
class Webhooks::Commercial::StripeController < ActionController::API
  HANDLED_EVENTS = %w[checkout.session.completed invoice.payment_failed invoice.paid invoice.voided].freeze

  def process_payload
    event = verified_event
    return head :bad_request if event.nil?

    handle(event) if HANDLED_EVENTS.include?(event['type'])

    head :ok
  end

  private

  # An unsigned payload is not from Stripe, and acting on it would let anyone
  # mark a sale as paid.
  def verified_event
    secret = GlobalConfig.get('STRIPE_WEBHOOK_SECRET')['STRIPE_WEBHOOK_SECRET']
    return nil if secret.blank?

    Stripe::Webhook.construct_event(request.body.read, request.headers['Stripe-Signature'], secret)
  rescue JSON::ParserError, Stripe::SignatureVerificationError => e
    Rails.logger.warn("[commercial webhook] rejected: #{e.message}")
    nil
  end

  def handle(event)
    return handle_invoice(event['type'], event['data']['object']) if event['type'].start_with?('invoice.')

    handle_checkout(event['data']['object'])
  end

  def handle_checkout(session)
    # `session` is a `Stripe::Checkout::Session` (a `Stripe::StripeObject`) —
    # it supports `[]` and method access but does NOT implement `dig`, so a
    # `session.dig('metadata', 'sales_quote_id')` here raised `NoMethodError`
    # and returned 500 to Stripe. Bracket-access it directly.
    metadata = session['metadata'] || {}
    return record_legacy_subscription_card(metadata, session) if metadata[Billing::LegacySubscriptionCard::METADATA_KEY].present?
    return record_account_token_card(metadata, session) if session['mode'] == 'setup' && metadata['account_id'].present?
    return record_renewal_payment(metadata, session) if metadata['license_renewal_id'].present?

    handle_sale_checkout(SalesQuote.find_by(id: metadata['sales_quote_id']), session)
  end

  def handle_sale_checkout(quote, session)
    return if quote.blank?

    session['mode'] == 'setup' ? record_token_card(quote, session) : record_payment(quote, session)
  end

  # Stripe retries until we answer, so the same payment arrives more than once.
  def record_payment(quote, session)
    return if quote.converted?

    # A subscription (the monthly card, the recurring card) is kept, so its
    # later invoices find their way back to the account.
    quote.update!(stripe_subscription_id: session['subscription']) if session['subscription'].present?
    Sales::CardRecurringScheduleJob.perform_later(quote.id) if quote.payment_method_card_recurring?
    quote.update!(status: :paid)
    quote.events.create!(event: 'payment_confirmed', metadata: { session_id: session['id'] })
    Sales::ConvertQuoteService.new(quote: quote).perform
    Sales::ClickupCrmSyncJob.perform_later(quote.id, 'paid_fields')
    Sales::CompleteSaleService.new(quote: quote).perform
  end

  # The recurring card picked on the renewal page: its subscription charges
  # the customer from now on.
  def record_renewal_payment(metadata, session)
    renewal = LicenseRenewal.find_by(id: metadata['license_renewal_id'])
    return if renewal.blank?

    Billing::RegisterRenewalPaymentService.new(renewal: renewal, paid_via: 'stripe', stripe_subscription_id: session['subscription']).perform
  end

  # Any subscription invoice an account owns follows the delinquency ladder;
  # the rest (token batches, subscriptions sold elsewhere) are not ours to act on.
  def handle_invoice(type, invoice)
    token_invoice = TokenInvoice.find_by(stripe_invoice_id: invoice['id'])
    return handle_token_invoice(type, token_invoice) if token_invoice
    return if type == 'invoice.voided'

    owner = Billing::SubscriptionAccountResolver.call(invoice)
    return if owner.nil?

    ladder = Billing::DelinquencyLadder.new(owner[:account])
    if type == 'invoice.paid'
      ladder.settle!(invoice: invoice, sales_quote: owner[:sales_quote])
    else
      ladder.start!(invoice: invoice, sales_quote: owner[:sales_quote])
    end
  end

  def handle_token_invoice(type, token_invoice)
    ladder = Billing::TokenInvoiceLadder.new(token_invoice)
    case type
    when 'invoice.paid' then ladder.settle!(paid_via: 'stripe')
    when 'invoice.voided' then ladder.void!
    end
  end

  # A card saved for the token charges on the payment page of the proposal,
  # before or after the subscription is paid. Once the sale is an account, the
  # card becomes the account's (Billing::TokenPaymentMethod).
  def record_token_card(quote, session)
    quote.update!(token_payment_method_id: session['setup_intent'])
    quote.events.create!(event: 'token_card_saved', metadata: { session_id: session['id'] })
    Billing::TokenPaymentMethod.new(quote.account).adopt_from_quote!(quote) if quote.account
    Sales::CompleteSaleService.new(quote: quote).perform
  end

  # The card an older monthly customer registered from an overdue notice.
  def record_legacy_subscription_card(metadata, session)
    account = Account.find_by(stripe_customer_id: session['customer'])
    return if account.nil?

    Billing::LegacySubscriptionCardJob.perform_later(account.id, metadata[Billing::LegacySubscriptionCard::METADATA_KEY], session['setup_intent'])
  end

  # A card saved from Minha assinatura → "Cadastrar cartão".
  def record_account_token_card(metadata, session)
    account = Account.find_by(id: metadata['account_id'])
    Billing::TokenPaymentMethod.new(account).save_card!(session['setup_intent']) if account
  end
end
