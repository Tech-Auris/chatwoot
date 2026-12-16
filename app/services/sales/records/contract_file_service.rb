# The signed contract PDF, fetched from Autentique at the time of the download
# (the file address may expire) and passed through our server. Only an address
# on Autentique's own domain is followed.
class Sales::Records::ContractFileService
  class Unavailable < StandardError; end

  ALLOWED_HOST = /(\A|\.)autentique\.com\.br\z/

  def initialize(contract, autentique: Integrations::Autentique::Client.new(timeout: 8))
    @contract = contract
    @autentique = autentique
  end

  def perform
    raise Unavailable, 'Contrato sem PDF assinado' unless @contract.status_signed? && @contract.autentique_document_id.present?

    url = @autentique.document(@contract.autentique_document_id).dig('files', 'signed')
    raise Unavailable, 'Autentique não devolveu o PDF assinado' unless autentique_url?(url)

    response = HTTParty.get(url, timeout: 15)
    raise Unavailable, "Autentique respondeu #{response.code}" unless response.success?

    response.body
  rescue Integrations::Autentique::Client::Error, HTTParty::Error, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
    raise Unavailable, "Autentique indisponível (#{e.class.name.demodulize})"
  end

  def filename
    "contrato-#{@contract.id}.pdf"
  end

  private

  def autentique_url?(url)
    uri = URI.parse(url.to_s)
    uri.scheme == 'https' && uri.host.to_s.match?(ALLOWED_HOST)
  rescue URI::InvalidURIError
    false
  end
end
