# Propostas (Padrão plan): the clinic's proposals for its patients. The reception lists them (by
# status, patient, contact or name), writes them with prices suggested by Pricing::ResolveService,
# sends the link in the patient's conversation (or copies it outside the 24h window) and moves the
# status by hand: approve, reject, awaiting financing, executed. Professionals don't reach it.
class Api::V1::Accounts::QuotesController < Api::V1::Accounts::BaseController
  include RequiresCapability

  PER_PAGE = 25

  requires_capability 'module.patients'
  before_action :ensure_padrao_plan
  before_action :fetch_quote, except: %i[index create suggested_price]
  rescue_from Quote::InvalidTransition, Quotes::SendService::CannotSend, with: :render_unprocessable

  def index
    quotes = filtered_quotes
    page = [params[:page].to_i, 1].max
    render json: {
      meta: { count: quotes.count, current_page: page, per_page: PER_PAGE },
      payload: quotes.includes(:patient, :professional, :clinic_unit).order(id: :desc)
                     .offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |quote| summary_json(quote) }
    }
  end

  def show
    render json: { payload: quote_json(@quote) }
  end

  def create
    quote = Current.account.quotes.new(quote_params)
    Quote.transaction do
      quote.save!
      quote.log_event('created', actor: Current.user)
    end
    render json: { payload: quote_json(quote) }
  end

  def update
    raise Quote::InvalidTransition, I18n.t('errors.quotes.not_editable') unless @quote.editable?

    @quote.update!(quote_params)
    render json: { payload: quote_json(@quote) }
  end

  def destroy
    raise Quote::InvalidTransition, I18n.t('errors.quotes.not_editable') unless @quote.draft?

    @quote.destroy!
    head :ok
  end

  # POST { conversation_id? } posts the link in the conversation; { copy_link: true } only marks it sent.
  def deliver
    service = Quotes::SendService.new(quote: @quote, user: Current.user, conversation: conversation)
    params[:copy_link].present? ? service.copy_link : service.perform
    render json: { payload: quote_json(@quote) }
  end

  def approve
    Quotes::ApproveService.new(quote: @quote, via: :staff, user: Current.user).perform
    render json: { payload: quote_json(@quote) }
  end

  def reject
    transition(:rejected)
  end

  def mark_financing
    transition(:awaiting_financing)
  end

  def execute
    transition(:executed, executed_at: Time.current)
  end

  # GET ?clinic_unit_id&clinic_procedure_id&professional_id: the private price of the procedure,
  # the professional's own (PPCP) when one is chosen, else the procedure's base price.
  def suggested_price
    procedure = ClinicProcedure.joins(:clinic_unit).where(clinic_units: { account_id: Current.account.id })
                               .find(params.require(:clinic_procedure_id))
    render json: { payload: suggested_price_for(procedure) }
  end

  private

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def fetch_quote
    @quote = Current.account.quotes.find(params[:id])
  end

  def filtered_quotes
    quotes = Current.account.quotes
    quotes = quotes.where(status: params[:status]) if params[:status].present?
    quotes = quotes.where(patient_id: params[:patient_id]) if params[:patient_id].present?
    patients = matching_patients
    patients ? quotes.where(patient_id: patients.select(:id)) : quotes
  end

  # The patients of a contact (`contact_id`) or by name (`q`), when either is given.
  def matching_patients
    patients = Current.account.patients
    patients = patients.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    patients = patients.where('full_name ILIKE ?', "%#{Quote.sanitize_sql_like(params[:q].to_s.strip)}%") if params[:q].present?
    patients if params[:contact_id].present? || params[:q].present?
  end

  def transition(status, **attributes)
    @quote.transition!(status, actor: Current.user, **attributes)
    render json: { payload: quote_json(@quote) }
  end

  def conversation
    Current.account.conversations.find(params[:conversation_id]) if params[:conversation_id].present?
  end

  def suggested_price_for(procedure)
    link = params[:professional_id].presence &&
           ProfessionalUnit.joins(:professional).find_by(professionals: { account_id: Current.account.id, id: params[:professional_id] },
                                                         clinic_unit_id: procedure.clinic_unit_id)
    return { state: procedure.price_state, amount_cents: procedure.base_price_cents } unless link

    Pricing::ResolveService.new(professional_unit: link, procedure: procedure).perform.slice(:state, :amount_cents)
  end

  def quote_params
    params.permit(:clinic_unit_id, :patient_id, :conversation_id, :professional_id, :valid_until, :discount_kind, :discount_percent,
                  :discount_cents, :installments_count, :suggested_method, :notes,
                  items_attributes: %i[id clinic_procedure_id name quantity unit_amount_cents _destroy])
  end

  def render_unprocessable(error)
    render json: { error: error.message, public_url: @quote&.public_url }, status: :unprocessable_entity
  end

  def summary_json(quote)
    quote.slice(:id, :number, :status, :valid_until, :total_cents, :installments_count).merge(
      display_number: quote.display_number, created_at: quote.created_at.iso8601,
      patient: { type: 'patient', id: quote.patient.id, full_name: quote.patient.full_name, display_name: quote.patient.display_name },
      professional_name: quote.professional&.name, clinic_unit_name: quote.clinic_unit.name
    )
  end

  def quote_json(quote)
    summary_json(quote).merge(
      quote.slice(:clinic_unit_id, :patient_id, :conversation_id, :professional_id, :subtotal_cents, :discount_kind, :discount_percent,
                  :discount_cents, :suggested_method, :notes, :approved_via)
    ).merge(
      public_url: quote.public_url, installments: quote.calculation.installments,
      sent_at: quote.sent_at&.iso8601, viewed_at: quote.viewed_at&.iso8601, approved_at: quote.approved_at&.iso8601,
      executed_at: quote.executed_at&.iso8601,
      items: quote.items.map { |item| item.slice(:id, :clinic_procedure_id, :name, :quantity, :unit_amount_cents, :total_cents) },
      events: quote.events.includes(:actor).map { |event| event_json(event) }
    )
  end

  def event_json(event)
    { id: event.id, event: event.event, actor_type: event.actor_type, actor_name: event.actor.try(:name) || event.actor.try(:full_name),
      created_at: event.created_at.iso8601 }
  end
end
