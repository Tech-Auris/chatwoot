# The customer picks how to pay a commercial offer (CommercialOffer) on its
# public page: PIX à vista on Banco Inter or card on AsaaS in up to
# `max_installments` interest-free parcels — one charge for the whole offer.
# The webhooks of each provider confirm it
# (Sales::RegisterCommercialOfferPaymentService). An offer given away in full
# has nothing to charge: accepting the terms pays it.
class Sales::CommercialOfferCheckoutService
  class Error < StandardError; end

  def initialize(offer:, payment_method:, installments: 1)
    @offer = offer
    @payment_method = payment_method.to_s
    @installments = installments.to_i
  end

  def perform
    ensure_payable!
    return Sales::RegisterCommercialOfferPaymentService.new(offer: offer, paid_via: 'courtesy').perform if offer.free?

    validate!
    return offer if same_payment_open?

    drop_open_payment
    offer.update!(payment_method: payment_method, installments: payment_method == 'card' ? installments : 1,
                  charge_amount: offer.charge_for(payment_method))
    open_payment!
    offer
  end

  private

  attr_reader :offer, :payment_method, :installments

  def ensure_payable!
    raise Error, 'Esta oferta não está mais disponível' unless offer.open?
    raise Error, 'Aceite os termos para continuar' if offer.terms_accepted_at.blank?
  end

  def validate!
    raise Error, 'Escolha PIX ou cartão' unless %w[pix card].include?(payment_method)
    return unless payment_method == 'card' && !installments.between?(1, offer.max_installments)

    raise Error, "Parcele em até #{offer.max_installments}x"
  end

  def same_payment_open?
    return offer.inter_pix_payload.present? if payment_method == 'pix' && offer.payment_method_pix?

    payment_method == 'card' && offer.payment_method_card? && offer.installments == installments && offer.asaas_invoice_url.present?
  end

  # A customer who comes back to pay another way leaves no live card charge
  # behind. A PIX already opened keeps its txid, so a late payment of it still
  # finds the offer.
  def drop_open_payment
    return if offer.asaas_installment_id.blank?

    Billing::ManualPayment.remove_asaas!(offer)
    offer.update!(asaas_installment_id: nil, asaas_invoice_url: nil)
  end

  def open_payment!
    manual_payment = Billing::ManualPayment.new(account: offer.account)
    description = "Oferta Auris · #{offer.summary}"
    return manual_payment.open_asaas!(offer, description: description) if payment_method == 'card'

    manual_payment.open_pix!(offer, txid_prefix: 'aurisoff', description: description, expires_in: offer.expires_at - Time.current)
  rescue Billing::ManualPayment::Error => e
    raise Error, e.message
  rescue Integrations::Inter::Client::Error, Integrations::Asaas::Client::Error => e
    raise Error, "Não foi possível abrir o pagamento: #{e.message}"
  end
end
