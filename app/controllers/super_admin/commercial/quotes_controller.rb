# Where the sales team builds a proposal during a meeting with a prospect.
#
# The prospect comes from the ClickUp pipeline (the deal lives there), the
# catalogue comes from Stripe, and what results is a draft proposal — the
# reservation and the public link come in the next step.
# rubocop:disable Metrics/ClassLength
class SuperAdmin::Commercial::QuotesController < SuperAdmin::ApplicationController
  rescue_from Integrations::Stripe::Client::Unauthorized, Integrations::Clickup::Client::Unauthorized do |e|
    render json: { error: "Credencial rejeitada: #{e.message}" }, status: :unauthorized
  end

  rescue_from Integrations::Stripe::Client::ProviderUnavailable, Integrations::Clickup::Client::ProviderUnavailable do |e|
    render json: { error: "Serviço indisponível: #{e.message}" }, status: :bad_gateway
  end

  rescue_from Sales::ClickupProspectSearchService::NotConfigured, Integrations::Stripe::Client::InvalidRequest do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def index; end

  # Catalogue, discounts and coupons for the cart. Prospects are not sent here:
  # the list is searched as the operator types.
  def data
    render json: { prices: catalog_prices, coupons: available_coupons, discounts: SalesDiscount.active.ordered.map(&:snapshot) }
  end

  def prospects
    render json: { prospects: Sales::ClickupProspectSearchService.new.search(params[:q]) }
  end

  # Prices the cart without persisting anything, so the seller sees the total
  # move as the meeting goes.
  def preview
    result = calculator.perform

    render json: { subtotal: result.subtotal, discount: result.discount, total: result.total, summary: result.summary,
                   applied_discounts: result.applied_discounts }
  end

  # Holds the proposal until a date and mirrors it onto the ClickUp task. The
  # same action renews an existing reservation — the seller pushing the deadline
  # is the same operation as setting it the first time.
  def reserve
    result = Sales::ReserveQuoteService.new(
      quote: quote, reserved_until: parsed_reserved_until, user: current_super_admin
    ).perform

    render json: {
      quote: serialize(result.quote),
      clickup_synced: result.clickup_synced,
      clickup_error: result.clickup_error
    }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def create
    return render_mixed_period_error if mixed_recurring_periods?
    return render_existing_accounts_warning if !params[:confirm_existing_account] && existing_accounts.exists?

    quote = SalesQuote.new(quote_attributes.merge(ad_click_attributes))
    quote.items = item_records

    apply_totals(quote)
    quote.save!
    quote.events.create!(event: 'created', user: current_super_admin, metadata: { items: quote.items.size })

    render json: { quote: serialize(quote) }, status: :created
  end

  private

  def quote
    @quote ||= SalesQuote.find(params[:id])
  end

  # The Vue picker posts a plain date (`YYYY-MM-DD`); parsing that gives
  # 00:00 of the day, which fails the `past?` guard when the seller picks
  # today. Coercing to the end of the day keeps the meaning of "the deal
  # is on hold through this whole day" and matches what the ClickUp task
  # shows to the sales team.
  def parsed_reserved_until
    value = params.require(:reserved_until).to_s
    parsed = Time.zone.parse(value)
    return nil if parsed.blank?

    date_only = value.match?(/\A\d{4}-\d{2}-\d{2}\z/)
    date_only ? parsed.end_of_day : parsed
  rescue ArgumentError
    nil
  end

  def stripe_client
    @stripe_client ||= Integrations::Stripe::Client.new
  end

  def calculator
    Sales::QuoteCalculatorService.new(
      items: submitted_items,
      discounts: selected_discounts,
      coupon: selected_coupon
    )
  end

  def selected_discounts
    SalesDiscount.active.ordered.where(id: Array(params[:discount_ids])).map(&:snapshot)
  end

  def submitted_items
    Array(params[:items]).map do |item|
      { unit_amount: item[:unit_amount].to_i,
        quantity: item[:quantity].presence&.to_i || 1,
        name: item[:name],
        # Carried through so the calculator can honour a Stripe coupon
        # scoped to specific products (`applies_to.products`).
        stripe_product_id: item[:stripe_product_id],
        recurring: item[:recurring_interval].present? }
    end
  end

  def item_records
    Array(params[:items]).map do |item|
      SalesQuoteItem.new(
        stripe_price_id: item[:stripe_price_id],
        stripe_product_id: item[:stripe_product_id],
        name: item[:name],
        unit_amount: item[:unit_amount].to_i,
        quantity: item[:quantity].presence&.to_i || 1,
        recurring_interval: item[:recurring_interval],
        kind: item[:kind].presence || :plan
      )
    end
  end

  def clickup_prospect
    @clickup_prospect ||= Sales::ClickupProspectSearchService.new.find(params.require(:clickup_task_id)) || {}
  end

  def quote_attributes
    prospect = clickup_prospect
    {
      seller: current_super_admin,
      clickup_task_id: params.require(:clickup_task_id),
      clickup_status: prospect[:status],
      clickup_status_synced_at: Time.current,
      # The task title is the person the seller talked to; the clinic is a custom
      # field that is usually still empty at this point and gets filled by the
      # prospect on the public form.
      prospect_name: prospect[:name],
      company_name: prospect[:clinic_name],
      prospect_email: prospect[:email],
      prospect_phone: prospect[:phone],
      coupon_id: params[:coupon_id].presence,
      billing_cycle: billing_cycle_from_items,
      status: :draft
    }
  end

  # The ad click behind the lead, for the Meta Purchase sent once paid. The
  # lead is created when the click happens, so its creation dates the click.
  def ad_click_attributes
    created_at = clickup_prospect[:created_at]
    { fbclid: clickup_prospect[:fbclid], fbclid_captured_at: created_at && Time.zone.at(created_at / 1000) }
  end

  # The plan item carries the period the whole proposal is on. Checkout
  # routes card payments by this — Stripe for monthly (a subscription
  # lives where the recurrence lives), AsaaS for semi/annual (paid in
  # instalments). Nil when the cart has no plan yet, which validation
  # will refuse on save; unknown periods are dropped so a stray
  # `billing_period` never blows up the create with an enum error.
  ALLOWED_BILLING_CYCLES = SalesQuote.billing_cycles.keys.freeze
  def billing_cycle_from_items
    plan_item = Array(params[:items]).find { |item| (item[:kind].presence || 'plan') == 'plan' }
    period = plan_item&.[](:billing_period).to_s
    ALLOWED_BILLING_CYCLES.include?(period) ? period : nil
  end

  # A cart with two different recurring periods (say monthly + annual) has
  # no coherent routing between Stripe and AsaaS — the picker already
  # blocks that on the frontend, but the backend refuses too so a stray
  # payload cannot slip past.
  RECURRING_PERIODS = %w[monthly semiannual annual].freeze
  def mixed_recurring_periods?
    periods = Array(params[:items]).map { |item| item[:billing_period].to_s }
                                   .select { |p| RECURRING_PERIODS.include?(p) }
                                   .uniq
    periods.length > 1
  end

  # A paid proposal always opens a new account (Sales::ConvertQuoteService), so
  # selling an upgrade to a customer this way duplicates the clinic — upgrades
  # go through Settings → My subscription. The seller is warned and can still go
  # ahead: the same person may be opening a second clinic.
  def existing_accounts
    email = clickup_prospect[:email].to_s.strip.downcase
    return Account.none if email.blank?

    owners = AccountUser.where(role: %i[administrator manager]).joins(:user).where(users: { email: email }).select(:account_id)
    Account.where(id: owners).or(Account.where('LOWER(email_contact) = ?', email)).order(:id)
  end

  def render_existing_accounts_warning
    accounts = existing_accounts.to_a
    names = accounts.map { |account| "#{account.name} (##{account.id})" }.join(', ')
    render json: { error: format(EXISTING_ACCOUNT_MESSAGE, names: names),
                   existing_accounts: accounts.map { |account| { id: account.id, name: account.name } } },
           status: :conflict
  end

  EXISTING_ACCOUNT_MESSAGE = (
    'Este cliente já tem conta no AurisChat: %<names>s. Pagar esta proposta cria uma conta nova. ' \
      'Para upgrade, use Configurações → Minha assinatura na conta do cliente.'
  ).freeze

  def render_mixed_period_error
    render json: { error: MIXED_PERIODS_MESSAGE }, status: :unprocessable_entity
  end

  MIXED_PERIODS_MESSAGE = (
    'O carrinho não pode misturar periodicidades diferentes (mensal, semestral, anual). ' \
      'Remova os itens de outra periodicidade antes de continuar.'
  ).freeze

  # Totals are frozen on the proposal: the catalogue moves, and what the
  # prospect was shown has to survive that.
  def apply_totals(quote)
    result = calculator.perform
    quote.subtotal_amount = result.subtotal
    quote.discount_amount = result.discount
    quote.total_amount = result.total
    quote.discount_summary = result.summary
    quote.meeting_discount_amount = result.meeting_discount_amount
    # Kept as the switch `SalesQuote#effective_*` reads to peel the expiring
    # discounts back off once the reservation ends.
    quote.meeting_discount = result.meeting_discount_amount.positive?
    quote.waivers_amount = result.waivers_amount
    quote.applied_discounts = result.applied_discounts
  end

  def selected_coupon
    return nil if params[:coupon_id].blank?

    available_coupons.find { |coupon| coupon[:id] == params[:coupon_id] }
  end

  # What the seller can put in the cart: the prices of products that are still
  # on sale, most used first — archived products keep their prices active in
  # Stripe, so filtering the price alone let a retired plan be sold again.
  def catalog_prices
    products = stripe_client.list_products(active: true).data.index_by(&:id)
    usage = price_usage_counts

    prices = stripe_client.list_prices.data.filter_map do |price|
      product = products[price.product]
      next if !price.active || product.nil?

      serialize_price(price, product, usage[price.id].to_i)
    end

    prices.sort_by { |price| [-price[:usage_count], price[:product_name].to_s.downcase] }
  end

  # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
  def serialize_price(price, product, usage_count)
    tiered = price.billing_scheme == 'tiered'
    tier_bands = tiered ? serialize_tiers(price) : nil
    starting = tier_bands&.first&.[](:unit_amount) || tier_bands&.first&.[](:flat_amount)

    {
      id: price.id, product_id: product.id, product_name: product.name.presence || price.nickname,
      product_description: product.description,
      # For a tiered price the top-level `unit_amount` is nil (the amount
      # depends on the quantity band), so we surface the first tier as
      # `starting_amount` and let the UI say "a partir de …". The full
      # `tiers` array travels along so the cart can price the row at
      # the band the seller's quantity lands in.
      unit_amount: price.unit_amount, currency: price.currency,
      tiered: tiered,
      tiers_mode: tiered ? price.tiers_mode : nil,
      tiers: tier_bands,
      starting_amount: starting,
      recurring_interval: price.recurring&.interval,
      billing_period: billing_period_of(price),
      category: category_of(product, price),
      usage_count: usage_count
    }
  end

  # rubocop:enable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

  # A Stripe tier looks like `{ up_to, unit_amount, flat_amount }`; ship a
  # plain-hash copy so JSON serialization keeps it flat, and the cart's
  # tier math has the same shape whether the source is Stripe or the
  # dev stub.
  def serialize_tiers(price)
    Array(price.tiers).map do |tier|
      { up_to: tier.up_to, unit_amount: tier.unit_amount, flat_amount: tier.flat_amount }
    end
  end

  # How often each price was actually sold. The catalogue grows and the team
  # sells a handful of combinations, so what has been sold before is the best
  # order we have for what comes first.
  def price_usage_counts
    SalesQuoteItem.group(:stripe_price_id).count
  end

  # Stripe describes a semiannual plan as six monthly intervals, so the period
  # only reads right once the count is taken with the interval.
  def billing_period_of(price)
    return 'one_off' if price.recurring.blank?

    months = price.recurring.interval == 'year' ? price.recurring.interval_count * 12 : price.recurring.interval_count

    case months
    when 1 then 'monthly'
    when 6 then 'semiannual'
    when 12 then 'annual'
    else 'other'
    end
  end

  # The subscription itself against everything sold beside it. A product says
  # so through `auris_category` in Stripe; without it, a recurring price is the
  # plan and a one-off is an extra, which is what the cart has always assumed.
  def category_of(product, price)
    declared = product.metadata&.[]('auris_category').presence
    return declared if %w[plan addon].include?(declared)

    price.recurring.present? ? 'plan' : 'addon'
  end

  def available_coupons
    @available_coupons ||= stripe_client.list_coupons.data.filter_map do |coupon|
      next unless coupon.valid

      { id: coupon.id, name: coupon.name, percent_off: coupon.percent_off, amount_off: coupon.amount_off, currency: coupon.currency,
        applies_to_products: coupon_applies_to_products(coupon) }
    end
  end

  # Two sources for the product scope, in priority order:
  #   1. `applies_to.products` — the official Stripe field, only returned
  #      when the coupon was created with the scope baked in and Stripe's
  #      current API version echoes it back.
  #   2. `metadata['applies_to_products']` — a fallback the operator sets
  #      on the coupon's metadata (comma-separated stripe product ids).
  #      Used for coupons whose scope is visible on the Stripe Dashboard
  #      but does not come back through the API — a real production case
  #      with "Isenção da Implantação" (id=VtojFZAd).
  def coupon_applies_to_products(coupon)
    from_field = coupon.respond_to?(:applies_to) ? Array(coupon.applies_to&.products) : []
    return from_field if from_field.any?

    coupon.metadata['applies_to_products'].to_s.split(',').map(&:strip).compact_blank
  end

  def serialize(quote)
    {
      id: quote.id, public_token: quote.public_token, access_code: quote.access_code,
      public_url: public_url_for(quote), qr_code: qr_code_for(quote),
      reserved_until: quote.reserved_until, phone_last4: quote.verification_phone_last4,
      prospect_name: quote.prospect_name,
      # What the reservation message greets and whether it offers the
      # special condition — see `commercialMessage.js`.
      contact_name: quote.prospect_name, seller_name: quote.seller.name,
      meeting_discount_active: quote.meeting_discount_active?,
      # Lead context on the "proposta criada" panel so the seller can
      # confirm at a glance who the deal is for without opening ClickUp.
      prospect_email: quote.prospect_email,
      prospect_phone: quote.prospect_phone,
      company_name: quote.company_name,
      subtotal_amount: quote.subtotal_amount,
      discount_amount: quote.discount_amount, total_amount: quote.total_amount,
      discount_summary: quote.discount_summary, status: quote.status
    }
  end

  def public_url_for(quote)
    sales_proposal_url(quote.public_token, host: ENV.fetch('FRONTEND_URL', request.base_url))
  end

  # Rendered here rather than in the browser: the seller shares the screen with
  # the customer during the meeting, and the QR has to be there on load.
  def qr_code_for(quote)
    svg = RQRCode::QRCode.new(public_url_for(quote)).as_svg(module_size: 4, standalone: true, use_path: true)
    "data:image/svg+xml;base64,#{Base64.strict_encode64(svg)}"
  end
end
# rubocop:enable Metrics/ClassLength
