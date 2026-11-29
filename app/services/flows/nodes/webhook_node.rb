# Webhook (HTTP): one https call (10 s, no retry, no internal network through
# SsrfFilter) with headers and a Liquid JSON body; 2xx follows "Sucesso" and
# can store response paths in custom attributes, anything else "Falha". The
# runner holds the execution as `executing` during the call, so a worker dying
# mid-call never calls twice.
class Flows::Nodes::WebhookNode < Flows::Nodes::BaseNode
  TIMEOUT = 10
  METHODS = %w[get post put patch].freeze
  PREVIEW_BYTES = 1024

  def enter
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = request
    success = response.code.to_i.between?(200, 299)
    log_request(started, status: response.code.to_i, body: response.body)
    store_response(response.body) if success
    continue(success ? 'success' : 'failure')
  rescue StandardError => e
    log_request(started, error: e.class.name)
    continue('failure')
  end

  private

  def request
    verb = METHODS.include?(data['method'].to_s.downcase) ? data['method'].downcase : 'post'
    options = { headers: headers, scheme_whitelist: %w[https], max_redirects: 0,
                http_options: { open_timeout: TIMEOUT, read_timeout: TIMEOUT } }
    options[:body] = render(data['body']) if verb != 'get' && data['body'].present?
    SsrfFilter.public_send(verb, render(data['url']).strip, options)
  end

  def headers
    secrets = flow.secret_values
    Array(data['headers']).each_with_object({ 'Content-Type' => 'application/json' }) do |header, all|
      next if header['key'].blank?

      value = header['secret'] ? secrets[header['id'].to_s] : render(header['value'])
      all[header['key']] = value.to_s
    end
  end

  def store_response(body)
    parsed = JSON.parse(body.to_s)
    Array(data['save']).each do |mapping|
      value = parsed.dig(*mapping['path'].to_s.split('.'))
      store_value({ 'type' => mapping['target'], 'key' => mapping['key'] }, value) unless value.nil? || mapping['key'].blank?
    end
  rescue JSON::ParserError, TypeError
    nil
  end

  def log_request(started, status: nil, body: nil, error: nil)
    url = render(data['url']).to_s.split('?').first
    log('http_request', method: data['method'].to_s.upcase, url: url, status: status, error: error,
                        duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
                        body_preview: body.to_s.byteslice(0, PREVIEW_BYTES)&.scrub)
  end
end
