# The proof of a terms acceptance, as a PDF: who accepted, when, from where,
# the proposal accepted, the full terms text of the version in force at the
# time with its hash and date, and the Autentique contract when there is one.
#
# A pending or cancelled acceptance has nothing to prove, and a stored text
# whose hash no longer matches is not printed as the text accepted.
class Sales::Records::AcceptanceProofService
  class NotSigned < StandardError; end
  class HashMismatch < StandardError; end
  class OverloadError < StandardError; end

  # Each render opens a Chromium of about 150 MB; same cap as the transcript.
  SEMAPHORE = Concurrent::Semaphore.new(ENV.fetch('ACCEPTANCE_PROOF_PDF_MAX_CONCURRENT', 2).to_i)
  ACQUIRE_TIMEOUT = 15

  # The acceptance asked for or, without a choice, the signed one of the hiring
  # (a sale), then the newest signed one.
  def self.default_acceptance(subject)
    signed = subject.terms_acceptances.status_signed.to_a
    signed.reverse.find { |acceptance| acceptance.sales_quote_id.present? && acceptance.kind_signature? } || signed.last
  end

  def initialize(acceptance)
    @acceptance = acceptance
  end

  def html
    raise NotSigned, 'Aceite pendente ou cancelado não gera comprovante' unless @acceptance.status_signed?

    unless Sales::Records::TermsTextService.hash_matches?(@acceptance.terms_version)
      Rails.logger.error("[Sales::Records] terms_version #{@acceptance.terms_version_id} content does not match its hash")
      raise HashMismatch, 'O texto guardado não confere com o hash da versão aceita'
    end

    ApplicationController.render(template: 'sales/records/acceptance_proof', layout: false, locals: locals)
  end

  def to_pdf
    body = html
    raise OverloadError, 'Muitos PDFs sendo gerados agora, tente de novo em instantes' unless SEMAPHORE.try_acquire(1, ACQUIRE_TIMEOUT)

    begin
      Sales::ContractPdfService.new(body).to_pdf
    ensure
      SEMAPHORE.release
    end
  end

  def filename
    "comprovante-aceite-#{@acceptance.id}.pdf"
  end

  private

  def locals
    quote = @acceptance.sales_quote
    {
      acceptance: @acceptance,
      origin: Sales::Records::LegalService.origin(@acceptance),
      signer_data_source: Sales::Records::LegalService::SIGNER_DATA_SOURCES[Sales::Records::LegalService.origin(@acceptance)],
      version: @acceptance.terms_version,
      quote: quote,
      contracts: quote ? quote.contracts.order(:created_at).to_a : [],
      format: Sales::Records::Format,
      generated_at: Time.current
    }
  end
end
