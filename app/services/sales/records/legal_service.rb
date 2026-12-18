# The legal side of the hiring: every terms acceptance (sale, renewal and
# re-signature campaign) with the version accepted, and the Autentique
# contracts with their signers. The terms text itself comes from
# TermsTextService, apart, because of its size.
class Sales::Records::LegalService
  include Sales::Records::Format

  NO_ACCEPTANCE = 'Sem aceite registrado. Não deduzir um aceite que não existe.'.freeze

  # Where the signer's name, e-mail and document came from. None of them was
  # typed by the person at the moment of the acceptance.
  SIGNER_DATA_SOURCES = {
    'venda' => 'Dados do cadastro da proposta, preenchidos pelo cliente antes do aceite.',
    'renovacao' => 'Dados deduzidos do contrato da renovação ou, na falta dele, da proposta ou do administrador da conta.',
    'campanha' => 'Dados do usuário logado na plataforma que assinou.'
  }.freeze

  def initialize(subject, autentique: Integrations::Autentique::Client.new(timeout: 8))
    @subject = subject
    @autentique = autentique
    @autentique_status = 'nao_consultado'
  end

  def perform
    acceptances = @subject.terms_acceptances.map { |acceptance| self.class.serialize_acceptance(acceptance) }
    contracts = @subject.contracts.map { |contract| serialize_contract(contract) }

    @subject.identity.merge(
      acceptances: acceptances,
      notice: (NO_ACCEPTANCE if acceptances.none? { |acceptance| acceptance[:status] == 'signed' }),
      contracts: contracts,
      sources: { autentique: @autentique_status }
    ).compact
  end

  def self.origin(acceptance)
    return 'campanha' if acceptance.kind_update?
    return 'venda' if acceptance.sales_quote_id.present?

    'renovacao'
  end

  def self.serialize_acceptance(acceptance)
    origin = origin(acceptance)
    {
      id: acceptance.id, origin: origin, status: acceptance.status,
      signer_name: acceptance.signer_name, signer_email: acceptance.signer_email, signer_document: acceptance.signer_document,
      signer_data_source: SIGNER_DATA_SOURCES[origin],
      signed_at: Sales::Records::Format.time(acceptance.signed_at),
      ip_address: acceptance.ip_address, user_agent: acceptance.user_agent,
      requested_at: Sales::Records::Format.time(acceptance.requested_at || acceptance.created_at),
      sales_quote_id: acceptance.sales_quote_id, account_id: acceptance.account_id,
      terms_version: serialize_version(acceptance.terms_version)
    }
  end

  def self.serialize_version(version)
    {
      id: version.id, content_hash: version.content_hash, document_date: version.document_date&.iso8601,
      source_url: version.source_url, fetched_at: Sales::Records::Format.time(version.fetched_at),
      content_length: version.content.to_s.length
    }
  end

  private

  def serialize_contract(contract)
    {
      id: contract.id, status: contract.status, person_type: contract.person_type,
      sales_quote_id: contract.sales_quote_id, account_id: contract.account_id, license_renewal_id: contract.license_renewal_id,
      template_version: contract.template_version, payment_method: contract.payment_method, installments: contract.installments,
      sent_at: time(contract.created_at), auris_signed_at: time(contract.auris_signed_at), signed_at: time(contract.signed_at),
      cancelled_at: time(contract.cancelled_at), deadline_at: time(contract.deadline_at),
      sandbox: contract.sandbox, signed_pdf_available: contract.status_signed? && contract.autentique_document_id.present?,
      signers: signers(contract)
    }
  end

  # Signers come from Autentique itself, the record of who signed and when.
  def signers(contract)
    return [] if contract.autentique_document_id.blank?

    document = @autentique.document(contract.autentique_document_id)
    @autentique_status = 'ok' unless @autentique_status == UNAVAILABLE
    Array(document['signatures']).map do |signature|
      { name: signature['name'], email: signature['email'], action: signature.dig('action', 'name'),
        viewed_at: signature.dig('viewed', 'created_at'), signed_at: signature.dig('signed', 'created_at'),
        rejected_at: signature.dig('rejected', 'created_at') }
    end
  rescue Integrations::Autentique::Client::Error, KeyError => e
    Rails.logger.warn("[Sales::Records] Autentique unavailable for contract #{contract.id}: #{e.class}")
    @autentique_status = UNAVAILABLE
    UNAVAILABLE
  end
end
