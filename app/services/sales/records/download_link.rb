# The MCP only reads JSON, so a PDF is handed over as a signed link that the
# person opens in the browser. It lasts 15 minutes and names who asked for it
# and which record, with no personal data in the URL.
module Sales::Records::DownloadLink
  PURPOSE = 'contracting_record_download'.freeze
  EXPIRES_IN = 15.minutes
  KINDS = %w[acceptance_proof contract_pdf].freeze

  module_function

  def generate(user:, kind:, record_id:, host:)
    token = verifier.generate({ 'user_id' => user.id, 'kind' => kind, 'record_id' => record_id }, purpose: PURPOSE, expires_in: EXPIRES_IN)
    { url: "#{host}/api/v1/super_admin/contracting_records/downloads/#{token}", expires_at: Sales::Records::Format.time(EXPIRES_IN.from_now) }
  end

  # nil when expired, tampered with or minted for another purpose.
  def read(token)
    verifier.verified(token.to_s, purpose: PURPOSE)
  end

  # URL-safe, so the token fits in a path segment.
  def verifier
    @verifier ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key(PURPOSE), url_safe: true, serializer: JSON)
  end
end
