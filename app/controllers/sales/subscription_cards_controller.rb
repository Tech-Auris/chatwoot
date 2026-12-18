# The public page where an older monthly customer registers the card of their
# subscription, at /cartao-assinatura/:token, from the overdue notices. No
# login: whoever pays may have no user on the platform. The token is signed and
# expires (Billing::LegacySubscriptionCard), and the page shows only the clinic
# and the open amount. The card itself is typed on Stripe's page, opened by a
# session created on the click, since those expire.
class Sales::SubscriptionCardsController < ActionController::Base
  layout 'sales_proposal'

  before_action :set_account

  def show
    render_page
  end

  def create
    return render_page unless %i[form declined].include?(state)

    session = registration.create_session(success: page_url(retorno: 1), cancel: page_url)
    redirect_to session.url, allow_other_host: true
  rescue Integrations::Stripe::Client::Error => e
    unavailable(e)
  end

  private

  def set_account
    @account = Billing::LegacySubscriptionCard.account_for(params[:token])
    render :expired, status: :not_found if @account.nil?
  end

  def render_page
    @state = state
    @amount = registration.open_amount if %i[form declined].include?(@state)
    render :show
  rescue Integrations::Stripe::Client::Error => e
    unavailable(e)
  end

  # The webhook charges the card in the background, so right after Stripe's
  # page the answer may not be known yet.
  def state
    return :settled unless @account.billing_overdue? && @account.billing_ladder_track.present?

    case registration.last_charge
    when :declined then :declined
    when :paid then :processing
    else registration_state
    end
  end

  def registration_state
    return :processing if params[:retorno].present?

    registration.available? ? :form : :unavailable
  end

  def unavailable(error)
    Rails.logger.warn("[subscription card] account #{@account.id}: #{error.message}")
    @state = :unavailable
    render :show, status: :service_unavailable
  end

  def registration
    @registration ||= Billing::LegacySubscriptionCard.new(account: @account)
  end

  def page_url(**)
    sales_subscription_card_url(params[:token], host: ENV.fetch('FRONTEND_URL', request.base_url), **)
  end
end
