# The page a clinic's patient opens from the proposal link. No login: the opaque token plus the last
# 4 digits of the patient's phone unlock it (a proposal carries health procedures, so the link alone
# is not enough), with the commercial page's rate limit (10 tries / 10 min per address). Access is
# kept in the session, not in the URL. The page carries the clinic's name, never the product's.
# Opening it marks the proposal viewed; the patient may approve it while open and valid.
class Quotes::PublicController < ActionController::Base # rubocop:disable Rails/ApplicationController
  ATTEMPT_LIMIT = 10
  ATTEMPT_WINDOW = 10.minutes

  layout 'quote_public'

  before_action :set_quote
  before_action :require_unlock, only: %i[show approve]

  def show
    mark_viewed
  end

  def unlock
    return render_locked(:too_many_requests, 'Muitas tentativas. Tente novamente em alguns minutos.') if rate_limited?

    register_attempt
    return render_locked(:unauthorized, 'Os dígitos não conferem.') unless @quote.verify_phone(submitted_last4)

    session[unlocked_key] = true
    redirect_to public_quote_path(@quote.public_token)
  end

  def approve
    Quotes::ApproveService.new(quote: @quote, via: :patient_link).perform
    redirect_to public_quote_path(@quote.public_token)
  rescue Quote::InvalidTransition => e
    render :show, status: :unprocessable_entity, locals: { error: e.message }
  end

  private

  def set_quote
    @quote = Quote.where.not(status: :draft).find_by!(public_token: params[:token])
  end

  def require_unlock
    render :locked, locals: { error: nil } unless session[unlocked_key]
  end

  def render_locked(status, error)
    render :locked, status: status, locals: { error: error }
  end

  def mark_viewed
    @quote.update!(viewed_at: Time.current) if @quote.viewed_at.nil?
    @quote.transition!(:viewed, actor: @quote.patient) if @quote.sent?
  end

  def submitted_last4
    params[:phone_last4].presence || Array(params[:phone_last4_digits]).join
  end

  def unlocked_key
    "quote_#{@quote.id}_unlocked"
  end

  # In Redis rather than in the Rails cache, which is a null store in some environments.
  def rate_limited?
    Redis::Alfred.get(attempts_key).to_i >= ATTEMPT_LIMIT
  end

  def register_attempt
    attempts = Redis::Alfred.incr(attempts_key)
    Redis::Alfred.with { |conn| conn.expire(attempts_key, ATTEMPT_WINDOW.to_i) } if attempts == 1
  end

  def attempts_key
    "quote_attempts/#{@quote.id}/#{request.remote_ip}"
  end
end
