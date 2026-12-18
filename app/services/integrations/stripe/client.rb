# Thin wrapper around the Stripe SDK for the Financeiro section. Every caller
# goes through this class (never Stripe::* directly) so credential resolution,
# timeouts and error translation stay uniform.
#
# The key is always passed per request instead of assigning `Stripe.api_key`.
# That global is process-wide, so mutating it from a request would leak the
# credential across threads under Puma and would also stomp on the Chatwoot
# Cloud billing services that read it from the environment.
#
# Error hierarchy is intentionally shallow — screens only need to tell
# "the key is wrong, tell the admin" from "Stripe hiccuped, retry".
class Integrations::Stripe::Client
  DEFAULT_TIMEOUT = 15
  PRODUCT_LIST_LIMIT = 100
  # Invoice due window when none is given. A week matches how the team already
  # bills by PIX: the invoice goes out, the customer pays within the period.
  DEFAULT_DAYS_UNTIL_DUE = 7
  # Reverse pointer stamped on the Stripe customer so the pairing is auditable
  # from the Stripe dashboard, not only from our database.
  ACCOUNT_METADATA_KEY = 'aurischat_account_id'.freeze
  # Where a payment received outside Stripe came in. Stamped on the invoice so
  # "how much came through AsaaS this month" is answerable from Stripe itself,
  # without a table of our own to keep in sync.
  PAID_VIA_METADATA_KEY = 'aurischat_paid_via'.freeze
  PAID_VIA_SOURCES = %w[inter asaas].freeze
  # Marks how an invoice was issued, so a batch can be recognized later.
  BILLING_SOURCE_METADATA_KEY = 'aurischat_billing_source'.freeze
  BILLING_PERIOD_METADATA_KEY = 'aurischat_billing_period'.freeze
  INVOICE_PAGE_SIZE = 25

  class Error < StandardError; end
  class Unauthorized < Error; end
  class ProviderUnavailable < Error; end
  class InvalidRequest < Error; end

  def initialize(api_key: nil)
    @api_key = api_key.presence || GlobalConfig.get('STRIPE_SECRET_KEY')['STRIPE_SECRET_KEY'].presence || ENV.fetch('STRIPE_SECRET_KEY', nil)
  end

  def configured?
    @api_key.present?
  end

  # Stripe's Account object carries no `livemode` flag (other resources do), so
  # the environment is read off the key itself: every publishable, secret and
  # restricted key embeds `_test_` or `_live_`. Anything else is reported as
  # unknown rather than optimistically assumed to be live.
  def key_mode
    return :test if @api_key.to_s.include?('_test_')
    return :live if @api_key.to_s.include?('_live_')

    :unknown
  end

  # Account behind the configured key. Used by the "test connection" panel to
  # prove the credential works and to surface whether it is a live or test key
  # before anyone charges a real customer.
  # `Account.retrieve(id = nil, opts = {})` validates the first argument as a
  # string when it is truthy, so the id has to be an explicit nil — passing an
  # empty hash there raises "argument must be a string" before any HTTP call.
  def account
    with_error_handling { Stripe::Account.retrieve(nil, request_options) }
  end

  # `active: true` asks Stripe for the catalogue as it stands today. The
  # products screen wants the archived ones too, which is why this is a choice
  # and not the default.
  def list_products(limit: PRODUCT_LIST_LIMIT, active: nil)
    payload = { limit: limit, expand: ['data.default_price'], active: active }.compact

    with_error_handling { Stripe::Product.list(payload, request_options) }
  end

  def create_product(name:, description: nil, active: true)
    with_error_handling do
      Stripe::Product.create({ name: name, description: description.presence, active: active }.compact, request_options)
    end
  end

  # Only the mutable fields are exposed. A Stripe product cannot change its id
  # and its prices are edited through their own endpoints.
  def update_product(product_id, attributes)
    with_error_handling { Stripe::Product.update(product_id, attributes, request_options) }
  end

  # Stripe only deletes products that never had a price; everything else is
  # archived. Archiving is what the ops team wants anyway — a deleted product
  # would break the invoices that reference it.
  def archive_product(product_id)
    update_product(product_id, { active: false })
  end

  def list_prices(product_id: nil, limit: PRODUCT_LIST_LIMIT)
    with_error_handling do
      # `expand: ['data.tiers']` is what makes tiered prices report their
      # levels — without it the picker sees `unit_amount = nil` and reads
      # every tiered plan as R$ 0,00.
      Stripe::Price.list(
        { product: product_id, limit: limit, expand: ['data.tiers'] }.compact,
        request_options
      )
    end
  end

  # A Stripe price is immutable: changing an amount means creating a new price
  # and archiving the old one. Callers surface that as "novo preço", never as
  # an edit.
  def create_price(product_id:, unit_amount:, currency:, recurring_interval: nil)
    payload = { product: product_id, unit_amount: unit_amount, currency: currency }
    payload[:recurring] = { interval: recurring_interval } if recurring_interval.present?

    with_error_handling { Stripe::Price.create(payload, request_options) }
  end

  def archive_price(price_id)
    with_error_handling { Stripe::Price.update(price_id, { active: false }, request_options) }
  end

  # Every customer on the account. `auto_paging_each` walks past the 100-item
  # page cap, which matters as soon as the catalog outgrows a single page.
  def list_customers
    with_error_handling do
      Stripe::Customer.list({ limit: PRODUCT_LIST_LIMIT }, request_options).auto_paging_each.to_a
    end
  end

  # Customers matching a typed term, by name, e-mail or phone. Stripe's search
  # index lags a change by up to a minute, which is harmless for a screen that
  # looks up customers created long before the invoice being chased.
  def search_customers(term, limit: PRODUCT_LIST_LIMIT)
    escaped = term.to_s.gsub(/["\\]/, '')
    return [] if escaped.blank?

    query = %(name~"#{escaped}" OR email~"#{escaped}" OR phone~"#{escaped}")

    with_error_handling { Stripe::Customer.search({ query: query, limit: limit }, request_options).data }
  end

  # The account id rides on `metadata` so the link is readable from the Stripe
  # dashboard and can be rebuilt from Stripe if our column is ever lost.
  def create_customer(name:, email: nil, account_id: nil)
    payload = { name: name, email: email.presence }.compact
    payload[:metadata] = { ACCOUNT_METADATA_KEY => account_id.to_s } if account_id.present?

    with_error_handling { Stripe::Customer.create(payload, request_options) }
  end

  def update_customer(customer_id, attributes)
    with_error_handling { Stripe::Customer.update(customer_id, attributes.compact, request_options) }
  end

  # Brazilian tax ids. Attaching one lets Stripe Checkout open with the document
  # already filled instead of asking the customer for it again.
  def create_tax_id(customer_id, type:, value:)
    with_error_handling { Stripe::Customer.create_tax_id(customer_id, { type: type, value: value }, request_options) }
  end

  def list_tax_ids(customer_id)
    with_error_handling { Stripe::Customer.list_tax_ids(customer_id, {}, request_options) }
  end

  def link_customer_to_account(customer_id, account_id)
    with_error_handling do
      Stripe::Customer.update(customer_id, { metadata: { ACCOUNT_METADATA_KEY => account_id.to_s } }, request_options)
    end
  end

  # Clearing a metadata key on Stripe means sending it as an empty string.
  def unlink_customer(customer_id)
    with_error_handling do
      Stripe::Customer.update(customer_id, { metadata: { ACCOUNT_METADATA_KEY => '' } }, request_options)
    end
  end

  # Every subscription, in any state. `status: 'all'` is what surfaces the
  # canceled and past_due ones — the default only returns the healthy ones,
  # which are exactly the rows nobody needs to look at.
  def list_subscriptions(customer_id: nil)
    with_error_handling do
      Stripe::Subscription.list({ status: 'all', limit: PRODUCT_LIST_LIMIT, customer: customer_id }.compact, request_options)
                          .auto_paging_each.to_a
    end
  end

  # One more line on an existing subscription. `price_data` lets the line carry
  # the customer's own cycle price under the catalogue product; the
  # `proration_behavior` says whether the part of the current period is billed
  # (`create_prorations`) or not (`none`, for a line already paid elsewhere).
  def create_subscription_item(subscription_id:, price_data:, quantity:, proration_behavior:)
    with_error_handling do
      Stripe::SubscriptionItem.create(
        { subscription: subscription_id, price_data: price_data, quantity: quantity, proration_behavior: proration_behavior },
        request_options
      )
    end
  end

  # Subscriptions are created to bill by invoice, never by card charge: part of
  # the customers pay by PIX outside Stripe (Banco Inter, AsaaS), and an
  # automatic charge would fail for exactly those. The invoice keeps Stripe as
  # the record of what was billed, and a payment received elsewhere is written
  # off against it (see `pay_invoice_out_of_band`).
  def create_subscription(customer_id:, price_id:, quantity: 1, days_until_due: DEFAULT_DAYS_UNTIL_DUE, coupon_id: nil)
    with_error_handling do
      Stripe::Subscription.create(
        {
          customer: customer_id,
          items: [{ price: price_id, quantity: quantity }],
          collection_method: 'send_invoice',
          days_until_due: days_until_due,
          # `discounts` is the parameter in this API version; the older `coupon`
          # is accepted silently by the SDK and dropped, leaving a subscription
          # billed at full price with nobody the wiser.
          discounts: discounts_for(coupon_id)
        }.compact,
        request_options
      )
    end
  end

  # Invoices, newest first. Stripe pages with a cursor rather than an offset, so
  # the caller passes the id of the last row it already has.
  def list_invoices(status: nil, customer_id: nil, limit: INVOICE_PAGE_SIZE, starting_after: nil)
    payload = { status: status.presence, customer: customer_id.presence, limit: limit, starting_after: starting_after.presence }.compact

    with_error_handling { Stripe::Invoice.list(payload, request_options) }
  end

  # Every open invoice, of one subscription or of the whole account, past the
  # page cap.
  def open_invoices(subscription_id: nil)
    payload = { status: 'open', subscription: subscription_id, limit: PRODUCT_LIST_LIMIT }.compact

    with_error_handling { Stripe::Invoice.list(payload, request_options).auto_paging_each.to_a }
  end

  # Issues an invoice for a customer.
  #
  # The invoice is created empty first and every item is bound to it by id:
  # an invoice item created loose would sit as "pending" on the customer and be
  # swept into whatever invoice closes next — including the subscription's.
  #
  # Finalizing is what turns a draft into a collectible invoice, which is the
  # state the write-off and the payment link need. The customer is only mailed
  # when `send_email` asks for it.
  #
  # Items are either a catalog price (`price_id` + quantity) or a free amount
  # (`description` + `unit_amount` in cents).
  # `options` carries the optional side of an invoice: `days_until_due`,
  # `description`, `metadata`, `coupon_id`, `send_email`, and `payment_method_id`
  # to charge a saved card right away instead of sending a payment link.
  def create_invoice(customer_id:, items:, **options)
    raise InvalidRequest, 'A fatura precisa de pelo menos um item' if items.blank?

    with_error_handling do
      invoice = Stripe::Invoice.create(
        { customer: customer_id, description: options[:description].presence, metadata: options[:metadata].presence,
          auto_advance: false, discounts: discounts_for(options[:coupon_id]),
          # Anything left pending on the customer by another flow stays out of
          # this invoice. A token charge must carry the token lines and nothing
          # else, whatever else is queued on that customer.
          pending_invoice_items_behavior: 'exclude' }.merge(collection_for(options)).compact,
        request_options
      )
      items.each { |item| create_invoice_item(invoice.id, customer_id, item) }
      deliver(Stripe::Invoice.finalize_invoice(invoice.id, {}, request_options), options)
    end
  end

  # The card a usage charge can be taken from: the customer's default one, else
  # the most recently saved (the sales flow saves it for the token charges
  # without making it the default). Nil when the customer has no card at all.
  def saved_card(customer_id)
    with_error_handling do
      customer = Stripe::Customer.retrieve(customer_id, request_options)
      cards = Stripe::Customer.list_payment_methods(customer_id, { type: 'card', limit: 10 }, request_options).data
      default_id = customer.try(:invoice_settings).try(:default_payment_method)
      cards.find { |card| card.id == default_id } || cards.first
    end
  end

  def retrieve_invoice(invoice_id)
    with_error_handling { Stripe::Invoice.retrieve(invoice_id, request_options) }
  end

  # Charges an open invoice on a given card. A declined card comes back as the
  # (still open) invoice, as in `create_invoice`.
  def charge_invoice(invoice_id, payment_method_id:)
    with_error_handling do
      Stripe::Invoice.pay(invoice_id, { payment_method: payment_method_id }, request_options)
    rescue ::Stripe::CardError
      Stripe::Invoice.retrieve(invoice_id, request_options)
    end
  end

  # The card a setup session saved (`seti_…` → `pm_…` and its customer).
  def retrieve_setup_intent(setup_intent_id)
    with_error_handling { Stripe::SetupIntent.retrieve(setup_intent_id, request_options) }
  end

  def retrieve_payment_method(payment_method_id)
    with_error_handling { Stripe::PaymentMethod.retrieve(payment_method_id, request_options) }
  end

  # Makes the card the one the customer's invoices are charged on.
  def set_default_payment_method(customer_id, payment_method_id)
    with_error_handling do
      Stripe::Customer.update(customer_id, { invoice_settings: { default_payment_method: payment_method_id } }, request_options)
    end
  end

  # Coupons available to be applied on a subscription or an invoice. Stripe has
  # no "archived" state for a coupon: it either exists or is deleted, and a
  # deleted one keeps applying to whoever already redeemed it.
  def list_coupons(limit: PRODUCT_LIST_LIMIT)
    with_error_handling { Stripe::Coupon.list({ limit: limit }, request_options) }
  end

  # Either a percentage or a fixed amount, never both — Stripe refuses the pair.
  # `product_ids` restricts the discount to those products, which is how a
  # coupon applies to one line of a subscription instead of the whole bill.
  def create_coupon(attributes)
    attributes = attributes.symbolize_keys
    percent_off = attributes[:percent_off]
    amount_off = attributes[:amount_off]
    raise InvalidRequest, 'Informe um percentual ou um valor de desconto' if percent_off.blank? && amount_off.blank?
    raise InvalidRequest, 'Escolha percentual ou valor, não os dois' if percent_off.present? && amount_off.present?

    with_error_handling { Stripe::Coupon.create(coupon_payload(attributes), request_options) }
  end

  # Deleting only stops the coupon from being applied again; discounts already
  # granted stay on the subscriptions that redeemed it.
  def delete_coupon(coupon_id)
    with_error_handling { Stripe::Coupon.delete(coupon_id, {}, request_options) }
  end

  # Hosted checkout for the sales flow. Installments are a Brazilian card
  # feature enabled on the account; the cap comes from the plan the customer
  # picked, and Stripe filters the offered plans down to it.
  # `options` carries `max_installments`, `metadata`, `mode` and
  # `subscription_data` — the last two are what turn the session into a
  # subscription instead of a single charge.
  def create_checkout_session(customer_id:, line_items:, urls:, **options)
    payload = {
      mode: options[:mode].presence || 'payment',
      customer: customer_id,
      line_items: line_items,
      success_url: urls.fetch(:success),
      cancel_url: urls.fetch(:cancel),
      metadata: options[:metadata] || {},
      payment_method_types: ['card'],
      # The fields are already filled from the customer; collection has to be on
      # for Checkout to show them at all.
      phone_number_collection: { enabled: true },
      tax_id_collection: { enabled: true },
      customer_update: { name: 'auto', address: 'auto' }
    }
    payload[:payment_method_options] = installment_options(options[:max_installments]) if options[:max_installments].to_i > 1
    payload[:subscription_data] = options[:subscription_data] if options[:subscription_data].present?

    with_error_handling { Stripe::Checkout::Session.create(payload, request_options) }
  end

  # Saves a card without charging it. Used for the token charges, which are
  # billed later against whatever the customer registers here.
  def create_setup_session(customer_id:, urls:, metadata: {})
    with_error_handling do
      Stripe::Checkout::Session.create(
        {
          mode: 'setup',
          customer: customer_id,
          currency: 'brl',
          success_url: urls.fetch(:success),
          cancel_url: urls.fetch(:cancel),
          metadata: metadata
        },
        request_options
      )
    end
  end

  def retrieve_checkout_session(session_id)
    with_error_handling { Stripe::Checkout::Session.retrieve(session_id, request_options) }
  end

  def retrieve_subscription(subscription_id)
    with_error_handling { Stripe::Subscription.retrieve(subscription_id, request_options) }
  end

  def update_subscription(subscription_id, attributes)
    with_error_handling { Stripe::Subscription.update(subscription_id, attributes, request_options) }
  end

  # Charges the subscription on a card from now on, instead of sending an
  # invoice. The card stays on the subscription: the customer's default one is
  # what the tokens are charged on.
  def charge_subscription_on_card(subscription_id, payment_method_id:)
    with_error_handling do
      Stripe::Subscription.update(subscription_id, { collection_method: 'charge_automatically', default_payment_method: payment_method_id },
                                  request_options)
    end
  end

  # Takes over an existing subscription so its future prices can be planned
  # in phases.
  def create_subscription_schedule_from(subscription_id)
    with_error_handling { Stripe::SubscriptionSchedule.create({ from_subscription: subscription_id }, request_options) }
  end

  # Products looked up by id, for the lines whose price was created inline at
  # checkout (`price_data`) and so never show up in the catalog listing.
  def retrieve_products(ids)
    return [] if ids.blank?

    with_error_handling { Stripe::Product.list({ ids: ids.uniq, limit: PRODUCT_LIST_LIMIT }, request_options).data }
  end

  # Moves one line of a subscription to a new amount from the next invoice on.
  # A Stripe price is immutable, so the line gets a fresh inline price on the
  # same product, currency and interval; `proration_behavior: 'none'` keeps the
  # current cycle at the old amount instead of billing the difference.
  def update_subscription_item(item, unit_amount:)
    price = item.price
    price_data = {
      currency: price.currency, product: price.product, unit_amount: unit_amount,
      recurring: { interval: price.recurring.interval, interval_count: price.recurring.interval_count }
    }

    with_error_handling do
      Stripe::SubscriptionItem.update(item.id, { price_data: price_data, proration_behavior: 'none' }, request_options)
    end
  end

  def retrieve_subscription_schedule(schedule_id)
    with_error_handling { Stripe::SubscriptionSchedule.retrieve(schedule_id, request_options) }
  end

  def update_subscription_schedule(schedule_id, attributes)
    with_error_handling { Stripe::SubscriptionSchedule.update(schedule_id, attributes, request_options) }
  end

  # Writes off an invoice paid outside Stripe (PIX at Banco Inter or AsaaS).
  #
  # The payment is registered first and the origin stamped after: if the stamp
  # failed we would have an invoice marked as paid missing only its source,
  # which someone can fix. The reverse order could leave an unpaid invoice
  # carrying a source, which reads as money that came in and did not.
  def pay_invoice_out_of_band(invoice_id, paid_via:)
    raise InvalidRequest, "Origem inválida: #{paid_via}" unless PAID_VIA_SOURCES.include?(paid_via.to_s)

    with_error_handling do
      invoice = Stripe::Invoice.pay(invoice_id, { paid_out_of_band: true }, request_options)
      Stripe::Invoice.update(invoice_id, { metadata: { PAID_VIA_METADATA_KEY => paid_via.to_s } }, request_options)
      invoice
    end
  end

  private

  def installment_options(max_installments)
    { card: { installments: { enabled: true,
                              plan: { count: max_installments.to_i, interval: 'month', type: 'fixed_count' } } } }
  end

  def discounts_for(coupon_id)
    return nil if coupon_id.blank?

    [{ coupon: coupon_id }]
  end

  def coupon_payload(attributes)
    duration = attributes[:duration].presence || 'once'
    payload = { name: attributes[:name], duration: duration }
    payload[:duration_in_months] = attributes[:duration_in_months].to_i if duration == 'repeating'
    payload[:max_redemptions] = attributes[:max_redemptions].to_i if attributes[:max_redemptions].present?
    payload[:applies_to] = { products: Array(attributes[:product_ids]) } if attributes[:product_ids].present?
    payload.merge(coupon_discount(attributes))
  end

  def coupon_discount(attributes)
    return { percent_off: attributes[:percent_off].to_f } if attributes[:percent_off].present?

    { amount_off: attributes[:amount_off].to_i, currency: attributes[:currency].presence || 'brl' }
  end

  # A card on hand is charged at once; otherwise the customer pays through the
  # invoice link within `days_until_due`.
  def collection_for(options)
    if options[:payment_method_id].present?
      { collection_method: 'charge_automatically', default_payment_method: options[:payment_method_id] }
    else
      { collection_method: 'send_invoice', days_until_due: options[:days_until_due].presence || DEFAULT_DAYS_UNTIL_DUE }
    end
  end

  # With auto_advance off Stripe never charges nor emails the invoice on its
  # own; a charge the customer has to pay asks for one of them, one already
  # paid elsewhere for neither.
  def deliver(invoice, options)
    return pay_with_card(invoice.id) if options[:payment_method_id].present?

    options[:send_email] ? Stripe::Invoice.send_invoice(invoice.id, {}, request_options) : invoice
  end

  # A declined card is an answer, not a failure: the invoice exists and stays
  # open, so it comes back for the caller to tell paid from unpaid.
  def pay_with_card(invoice_id)
    Stripe::Invoice.pay(invoice_id, {}, request_options)
  rescue ::Stripe::CardError
    Stripe::Invoice.retrieve(invoice_id, request_options)
  end

  def create_invoice_item(invoice_id, customer_id, item)
    payload = { customer: customer_id, invoice: invoice_id }

    if item[:price_id].present?
      # Since API 2025-03-31.basil a catalog price goes under `pricing`; the old
      # top-level `price` is rejected as an unknown parameter.
      payload[:pricing] = { price: item[:price_id] }
      payload[:quantity] = item[:quantity].presence || 1
    else
      # A free amount carries the whole line total, so the quantity is folded
      # into it — Stripe rejects `amount` together with `quantity`.
      payload[:amount] = item[:unit_amount].to_i * (item[:quantity].presence || 1).to_i
      payload[:currency] = item[:currency].presence || 'brl'
      payload[:description] = item[:description].presence || 'Cobrança avulsa'
    end

    Stripe::InvoiceItem.create(payload, request_options)
  end

  def request_options
    { api_key: @api_key }
  end

  def with_error_handling
    raise Unauthorized, 'STRIPE_SECRET_KEY is not configured' unless configured?

    yield
  rescue ::Stripe::AuthenticationError, ::Stripe::PermissionError => e
    raise Unauthorized, e.message
  rescue ::Stripe::InvalidRequestError => e
    raise InvalidRequest, e.message
  rescue ::Stripe::APIConnectionError, ::Stripe::APIError => e
    raise ProviderUnavailable, e.message
  end
end
