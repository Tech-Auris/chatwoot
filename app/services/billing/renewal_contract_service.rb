# The contract a renewal asks to sign again (Billing::RenewalContractRequirement):
# the template in force, filled with the data the customer confirmed and the
# renewal's own terms — what they hold at the renewal price, the period that
# starts on the due date and the payment method they picked —, sent to
# Autentique with Auris signing first, like the sale
# (Sales::GenerateContractService).
class Billing::RenewalContractService
  class Error < StandardError; end

  def initialize(renewal:, form:, client: Integrations::Autentique::Client.new)
    @renewal = renewal
    @form = form
    @client = client
  end

  def perform
    ensure_payment_method!
    cancel_current!
    contract = SalesContract.create!(
      account: renewal.account, license_renewal: renewal, sales_contract_template: SalesContractTemplate.current, status: :failed,
      person_type: form.person_type, data: form.data, payment_method: form.payment_method, sandbox: sandbox?,
      installments: form.payment_method == 'pix' ? 1 : pricing.installments
    )
    renewal.update!(sales_contract: contract)
    send_to_autentique(contract)
    contract
  end

  private

  attr_reader :renewal, :form, :client

  def pricing
    @pricing ||= Billing::RenewalPricing.new(renewal)
  end

  def ensure_payment_method!
    method = form.payment_method.to_s
    offered = %w[pix card].include?(method) || (method == 'boleto' && renewal.boleto_available?) ||
              (method == 'card_recurring' && renewal.card_recurring_available?)
    raise Error, 'Forma de pagamento não disponível para esta renovação' unless offered
  end

  # Editing the data replaces the contract; a signed one is never replaced.
  def cancel_current!
    current = renewal.sales_contract
    return if current.nil? || current.status_cancelled?
    raise Error, 'O contrato já foi assinado' if current.status_signed?

    client.delete_document(current.autentique_document_id) if current.autentique_document_id.present?
    current.update!(status: :cancelled, cancelled_at: Time.current)
  rescue Integrations::Autentique::Client::Error => e
    Rails.logger.warn("Autentique: could not delete document #{current.autentique_document_id}: #{e.message}")
    current.update!(status: :cancelled, cancelled_at: Time.current)
  end

  def send_to_autentique(contract)
    document = client.create_document(name: "Contrato Auris (renovação) – #{form.pj? ? form.razao_social : form.nome}",
                                      io: StringIO.new(pdf_for(contract)), filename: "contrato-auris-renovacao-#{renewal.id}.pdf",
                                      signers: signers(contract), deadline_at: nil, sandbox: contract.sandbox)
    contract.update!(autentique_document_id: document['id'], signing_url: signing_url(document, contract))
    sign_for_auris!(contract) if Sales::ContractSettings.auto_sign?
    contract.update!(status: :awaiting_signature, error_message: nil)
  rescue Integrations::Autentique::Client::Error => e
    contract.update!(status: :failed, error_message: e.message)
    raise Error, e.message
  end

  def sign_for_auris!(contract)
    client.sign_document(contract.autentique_document_id)
    contract.update!(auris_signed_at: Time.current)
  end

  def pdf_for(contract)
    variables = Billing::RenewalContractVariables.for(renewal: renewal, pricing: pricing, data: contract.data,
                                                      payment_method: contract.payment_method)
    html = Sales::ContractTemplateRenderer.new(content: contract.sales_contract_template.content, variables: variables,
                                               person_type: contract.person_type).render
    Sales::ContractPdfService.new(html).to_pdf
  end

  def signers(contract)
    customer = { email: contract.signer_email, action: 'SIGN' }
    return [customer] unless Sales::ContractSettings.auto_sign?

    [{ email: client.me['email'], action: 'SIGN' }, customer]
  end

  def signing_url(document, contract)
    signature = Array(document['signatures']).find { |sig| sig['email'].to_s.casecmp?(contract.signer_email.to_s) }
    return if signature.nil?

    signature.dig('link', 'short_link').presence || client.signature_link(signature['public_id'])
  end

  def sandbox?
    ActiveModel::Type::Boolean.new.cast(GlobalConfigService.load('AUTENTIQUE_SANDBOX', 'true').to_s)
  end
end
