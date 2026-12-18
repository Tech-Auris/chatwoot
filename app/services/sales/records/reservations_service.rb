# The sales team's follow-up of the reservations: where each proposal stands in
# the hiring journey, the plan, the discounts, the deadline and the payment.
# Never the CPF, the access code nor the proposal link.
class Sales::Records::ReservationsService
  include Sales::Records::Format

  PER_PAGE = 50
  # Stages are worked out per row, so a stage filter reads the newest ones.
  STAGE_SCAN_LIMIT = 1000

  STAGES = %w[
    rascunho aguardando_dados aguardando_termos aguardando_formulario_contrato contrato_gerado contrato_com_falha
    aguardando_pagamento aguardando_cartao_tokens pago conta_criada vencida cancelada
  ].freeze
  SITUATIONS = %w[ativa vencida fechada cancelada].freeze

  def initialize(params)
    @params = params
  end

  def perform
    rows = scope.to_a
    rows = rows.select { |quote| stage(quote) == @params[:stage] } if @params[:stage].present?
    page = [@params[:page].to_i, 1].max
    slice = rows.slice((page - 1) * PER_PAGE, PER_PAGE) || []

    { reservations: slice.map { |quote| serialize(quote) }, stages: STAGES, situations: SITUATIONS,
      meta: { page: page, per_page: PER_PAGE, total_count: rows.size } }
  end

  private

  def scope
    scope = SalesQuote.includes(:seller, :contracts, :account).order(created_at: :desc)
    scope = scope.where(id: @params[:quote_id]) if @params[:quote_id].present?
    scope = situation_scope(scope, @params[:situation]) if @params[:situation].present?
    scope = scope.where(reserved_until: Date.parse(@params[:due_from]).in_time_zone(TIME_ZONE).beginning_of_day..) if @params[:due_from].present?
    scope = scope.where(reserved_until: ..Date.parse(@params[:due_to]).in_time_zone(TIME_ZONE).end_of_day) if @params[:due_to].present?
    scope.limit(STAGE_SCAN_LIMIT)
  end

  def situation_scope(scope, situation)
    case situation
    when 'cancelada' then scope.where(status: :cancelled)
    when 'fechada' then scope.where(status: :converted)
    when 'vencida' then open_scope(scope).where('status = :expired OR reserved_until IS NULL OR reserved_until < :now',
                                                expired: SalesQuote.statuses[:expired], now: Time.current)
    when 'ativa' then open_scope(scope).where.not(status: :expired).where(reserved_until: Time.current..)
    else scope.none
    end
  end

  def open_scope(scope)
    scope.where.not(status: %i[cancelled converted])
  end

  def situation(quote)
    return 'cancelada' if quote.cancelled?
    return 'fechada' if quote.converted?
    return 'vencida' if quote.expired? || !quote.reservation_active?

    'ativa'
  end

  def stage(quote) # rubocop:disable Metrics/CyclomaticComplexity
    case quote.status
    when 'draft' then 'rascunho'
    when 'reserved' then 'aguardando_dados'
    when 'details_confirmed' then 'aguardando_termos'
    when 'signed' then signed_stage(quote)
    when 'paid', 'converted' then paid_stage(quote)
    when 'expired' then 'vencida'
    when 'cancelled' then 'cancelada'
    end
  end

  def signed_stage(quote)
    return 'aguardando_pagamento' unless contract_required?(quote)

    contract = current_contract(quote)
    return 'aguardando_formulario_contrato' if contract.nil?
    return 'contrato_gerado' if contract.status_awaiting_signature?
    return 'aguardando_pagamento' if contract.status_signed?

    'contrato_com_falha'
  end

  def paid_stage(quote)
    return 'aguardando_cartao_tokens' unless quote.token_card_settled? || quote.account&.token_payment_method_id.present?

    quote.converted? ? 'conta_criada' : 'pago'
  end

  # Same rule as SalesQuote#contract_required?, on the preloaded contracts.
  def contract_required?(quote)
    return false unless quote.billing_cycle_semiannual? || quote.billing_cycle_annual?

    quote.contracts.any? || contract_step_enabled?
  end

  def contract_step_enabled?
    @contract_step_enabled = Sales::ContractSettings.enabled? if @contract_step_enabled.nil?
    @contract_step_enabled
  end

  # Same rule as SalesQuote#current_contract, on the preloaded contracts.
  def current_contract(quote)
    quote.contracts.select(&:status_signed?).max_by(&:signed_at) ||
      quote.contracts.reject(&:status_cancelled?).max_by(&:created_at)
  end

  def payment_status(quote)
    return 'pago' if quote.paid? || quote.converted?
    return 'aguardando_pagamento' if quote.signed?

    'nao_iniciado'
  end

  def serialize(quote) # rubocop:disable Metrics/AbcSize
    contract = current_contract(quote)
    {
      id: quote.id, name: quote.company_name.presence || quote.prospect_name, seller: quote.seller&.name,
      status: quote.status, stage: stage(quote), situation: situation(quote), clickup_status: quote.clickup_status,
      reserved_until: time(quote.reserved_until), created_at: time(quote.created_at), account_id: quote.account_id,
      billing_cycle: quote.billing_cycle, payment_label: quote.payment_method_label, payment_status: payment_status(quote),
      subtotal: money(quote.subtotal_amount), discount: money(quote.effective_discount_amount), total: money(quote.effective_total_amount),
      discount_summary: quote.effective_discount_summary,
      discounts: quote.applied_discounts.map { |discount| { label: discount['label'], amount: money(discount['amount']) } },
      contract: contract && { status: contract.status, signed_at: time(contract.signed_at) },
      token_card: token_card(quote)
    }
  end

  def token_card(quote)
    return 'cadastrado' if quote.token_payment_method_id.present? || quote.account&.token_payment_method_id.present?
    return 'dispensado' if quote.token_card_waived_at.present?

    'faltando'
  end
end
