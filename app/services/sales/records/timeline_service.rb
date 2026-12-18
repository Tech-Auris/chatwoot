# The events of the proposals of an account (or of one proposal), oldest first,
# on the Brasília clock. Only the event and who did it: the metadata stays out,
# it may carry payment data or tokens.
class Sales::Records::TimelineService
  include Sales::Records::Format

  LABELS = {
    'created' => 'Proposta criada',
    'opened_by_prospect' => 'Proposta aberta pelo cliente',
    'details_filled' => 'Dados confirmados pelo cliente',
    'contract_generated' => 'Contrato gerado',
    'contract_signed' => 'Contrato assinado',
    'checkout_started' => 'Pagamento iniciado',
    'asaas_installment_created' => 'Cobrança criada na AsaaS',
    'inter_pix_cob_created' => 'Cobrança PIX criada no Inter',
    'awaiting_pix_payment' => 'Aguardando pagamento PIX',
    'payment_confirmed' => 'Pagamento confirmado',
    'asaas_payment_registered' => 'Pagamento AsaaS registrado',
    'pix_payment_registered' => 'Pagamento PIX registrado',
    'inter_pix_received' => 'PIX recebido no Inter',
    'token_card_saved' => 'Cartão dos tokens cadastrado',
    'token_card_waived' => 'Cartão dos tokens dispensado',
    'converted' => 'Convertida em conta',
    'cancelled' => 'Proposta cancelada'
  }.freeze

  def initialize(subject)
    @subject = subject
  end

  def perform
    events = SalesQuoteEvent.where(sales_quote_id: @subject.quote_ids).includes(:user).order(:created_at, :id)
    acceptances = @subject.terms_acceptances.status_signed.to_a

    @subject.identity.merge(events: (events.map { |event| serialize(event) } + acceptances.map { |acceptance| acceptance_event(acceptance) })
                                       .sort_by { |event| event[:at].to_s })
  end

  private

  def serialize(event)
    { at: time(event.created_at), sales_quote_id: event.sales_quote_id, event: event.event,
      label: LABELS.fetch(event.event, event.event.humanize), by: event.user&.name }
  end

  # The acceptance is not a proposal event, but it is the step the legal
  # answer hinges on.
  def acceptance_event(acceptance)
    { at: time(acceptance.signed_at), sales_quote_id: acceptance.sales_quote_id, event: 'terms_accepted',
      label: "Termos aceitos (#{Sales::Records::LegalService.origin(acceptance)})", by: acceptance.signer_name }
  end
end
