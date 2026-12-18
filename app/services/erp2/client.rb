# The REST API of ERP 2 (`erp_sources` id 2), shared by the agenda and the
# catalog links: base URL from the ERP's `api_url`, the account's
# `access_token` in the `x-access-token` header, the `content` of the answer.
#
# A failure raises Error with a `reason` (unreachable, unauthorized,
# erp_status, api_url_missing) each caller turns into its own message; the
# ERP's 409 ("not found") raises NotFound.
class Erp2::Client
  class Error < StandardError
    attr_reader :reason, :status

    def initialize(reason, status = nil)
      @reason = reason
      @status = status
      super(reason.to_s)
    end
  end

  class NotFound < Error; end

  HTTP_TIMEOUT = 15

  def initialize(integration)
    @integration = integration
  end

  def get(path, query = {})
    response = HTTParty.get("#{base_url}/#{path}", query: query, headers: { 'x-access-token' => @integration.config['access_token'].to_s },
                                                   timeout: HTTP_TIMEOUT)
    check!(response)
    response.parsed_response['content']
  rescue HTTParty::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError
    raise Error, :unreachable
  end

  private

  def check!(response)
    raise NotFound, :not_found if response.code == 409
    raise Error, :unauthorized if [401, 403].include?(response.code)

    body = response.parsed_response
    return if response.success? && body.is_a?(Hash) && body['success']

    raise Error.new(:erp_status, response.code)
  end

  def base_url
    url = @integration.erp_source.api_url.presence
    raise Error, :api_url_missing unless url

    url.chomp('/')
  end
end
