# The page the prospect opens. There is no login here — the link carries an
# opaque token, and the two halves the seller sends over WhatsApp (a six digit
# code and the last four digits of the prospect's own number) unlock it.
#
# Access is kept in the session rather than in the URL so the unlocked address
# is not something that can be forwarded further.
class Sales::ProposalsController < ActionController::Base # rubocop:disable Metrics/ClassLength
  ATTEMPT_LIMIT = 10
  ATTEMPT_WINDOW = 10.minutes

  include Sales::ProposalContractGate

  layout 'sales_proposal'

  before_action :set_proposal
  before_action :reject_cancelled
  before_action :require_unlock, only: [:show, :save_details, :checkout, :pay, :payment_return, :tokens, :save_token_card]
  before_action :remember_buyer_browser!, only: :pay

  def show
    @items = @proposal.items
    @monthly_charge = Sales::CheckoutService.monthly_charge_for(@proposal)
    # The link never changes, so opening it has to land on the step that is
    # still open. Offering the plan again to somebody who already signed is how
    # the same proposal collected two signatures.
    return redirect_to open_step_path if open_step_path.present?

    # The prospect only sees the confirmation once we know who they are: name,
    # phone, e-mail and document are what the contract and the invoice need.
    return render :details unless @proposal.details_complete?

    # Semiannual and annual plans go on to the terms page, which recaps the plan.
    redirect_to sales_proposal_terms_path(@proposal.public_token) if @proposal.contract_required?
  end

  def save_details
    result = Sales::ProspectDetailsService.new(quote: @proposal, attributes: details_params).perform
    @clickup_error = result.clickup_error

    redirect_to sales_proposal_path(@proposal.public_token)
  rescue ActiveRecord::RecordInvalid => e
    @items = @proposal.items
    render :details, status: :unprocessable_entity, locals: { error: e.record.errors.full_messages.to_sentence }
  end

  def unlock
    return render :locked, status: :too_many_requests, locals: { error: 'Muitas tentativas. Tente novamente em alguns minutos.' } if rate_limited?

    register_attempt

    if @proposal.verify_access(code: submitted_access_code, phone_last4: submitted_phone_last4)
      session[unlocked_key] = true
      @proposal.events.create!(event: 'opened_by_prospect', metadata: { ip: request.remote_ip })
      redirect_to sales_proposal_path(@proposal.public_token)
    else
      render :locked, status: :unauthorized, locals: { error: 'Código ou telefone não conferem.' }
    end
  end

  # The payment page: the card for the token charges and the subscription,
  # side by side, each settled on its own and in any order. The implantation
  # only starts once both are (Sales::CompleteSaleService), so the page stays
  # the place to come back to until then.
  def checkout
    @items = @proposal.items
    return redirect_to sales_proposal_path(@proposal.public_token) unless @proposal.details_complete?
    return redirect_to contract_step_path if contract_pending?

    @contract = signed_contract
    load_payment_states
    load_checkout_data if @subscription_state == :pending
  rescue Sales::TermsFetcherService::Unavailable => e
    @terms_error = e.message
  end

  # Signs the terms and starts the payment. The signature is recorded here
  # because this is the only place that knows the address and the browser the
  # acceptance came from.
  def pay
    return redirect_to pay_redirect_path, allow_other_host: true if pay_redirect_path
    return render_checkout_error('É preciso aceitar os termos de uso') unless signed_contract || params[:accept_terms] == '1'

    # The signature points at the very text the page rendered, not at whatever
    # the site serves now — otherwise the customer could sign a wording that
    # changed between reading and clicking. With the contract step the terms
    # were already accepted on their own page.
    sign_terms!(params[:terms_version_id]) unless signed_contract
    result = Sales::CheckoutService.new(quote: @proposal, payment_method: chosen_payment_method, urls: checkout_urls).perform

    return redirect_to result.checkout_url, allow_other_host: true if result.checkout_url.present?

    redirect_to sales_proposal_checkout_path(@proposal.public_token)
  rescue Sales::TermsFetcherService::Unavailable, Sales::CheckoutService::TermsNotAccepted,
         Sales::CheckoutService::UnsupportedPaymentMethod,
         Integrations::Stripe::Client::Error, Integrations::Asaas::Client::Error => e
    render_checkout_error(e.message)
  end

  # The old return address of the subscription checkout, still on the Stripe
  # sessions opened before the payment page took both halves.
  def payment_return
    redirect_to sales_proposal_checkout_path(@proposal.public_token, retorno: 'assinatura')
  end

  # The old tokens step, still in links already sent.
  def tokens
    redirect_to sales_proposal_checkout_path(@proposal.public_token)
  end

  # Opens the Stripe page where the card for the token charges is saved —
  # nothing is charged now. Available as soon as the payment page is, before
  # or after the subscription is paid.
  def save_token_card
    return redirect_to sales_proposal_path(@proposal.public_token) unless @proposal.details_complete?
    return redirect_to contract_step_path if contract_pending?
    return redirect_to sales_proposal_checkout_path(@proposal.public_token) if @proposal.token_card_settled?

    session = Integrations::Stripe::Client.new.create_setup_session(
      customer_id: stripe_customer_id,
      urls: { success: sales_proposal_checkout_url(@proposal.public_token, retorno: 'tokens', host: public_host),
              cancel: sales_proposal_checkout_url(@proposal.public_token, host: public_host) },
      metadata: { sales_quote_id: @proposal.id }
    )

    redirect_to session.url, allow_other_host: true
  rescue Integrations::Stripe::Client::Error => e
    render_checkout_error(e.message)
  end

  # Where the customer keeps coming back to once both halves are settled,
  # until the account is live. Before that, the payment page is the one.
  def status
    return redirect_to sales_proposal_checkout_path(@proposal.public_token) unless @proposal.sale_complete?

    @items = @proposal.items
  end

  private

  # Where the proposal is, when that is somewhere other than the plan:
  #
  #   paid and tokens settled -> the tracking page, nothing left to do here
  #   signed or paid          -> the payment page, with what is already done
  #                              marked and what is missing still open
  #
  # Anything else is still being put together and belongs on the plan.
  def open_step_path
    return sales_proposal_status_path(@proposal.public_token) if @proposal.sale_complete?

    sales_proposal_checkout_path(@proposal.public_token) if settled? || @proposal.signed?
  end

  # What each half of the payment page shows. Coming back from Stripe or
  # AsaaS (`retorno`) only says the confirmation is on its way: the webhook is
  # what settles either half, never the redirect.
  def load_payment_states
    @tokens_state = tokens_state
    @subscription_state = subscription_state
    @confirming = [@tokens_state, @subscription_state].include?(:confirming)
  end

  def tokens_state
    return :waived if @proposal.token_card_waived_at.present?
    return :done if @proposal.token_payment_method_id.present?

    params[:retorno] == 'tokens' ? :confirming : :pending
  end

  # PIX is paid on this very page, so it never comes back from anywhere. A
  # PIX or an AsaaS link already opened waits for the money, unless the
  # customer asked to pay another way (`trocar`).
  def subscription_state
    return :done if settled?
    return :confirming if params[:retorno] == 'assinatura' && !@proposal.payment_method_pix?

    awaiting_payment? ? :awaiting : :pending
  end

  def awaiting_payment?
    @proposal.signed? && params[:trocar].blank? && (@proposal.payment_method_pix? || @proposal.asaas_invoice_url.present?)
  end

  # Every new AsaaS checkout takes down the open book and opens another, so
  # paying again with the same method only goes back to the open one.
  def pay_redirect_path
    return pay_blocked_path if pay_blocked_path

    @proposal.asaas_invoice_url if @proposal.signed? && @proposal.asaas_invoice_url.present? &&
                                   @proposal.payment_method == chosen_payment_method.to_s
  end

  # The money is in, or the account already exists.
  def settled?
    @proposal.paid? || @proposal.converted?
  end

  # The customer exists in Stripe from the card checkout, and for a PIX sale
  # only when the payment is registered — but the card for the token charges is
  # saved before that, and it has to hang off a customer we can bill later.
  def stripe_customer_id
    @proposal.stripe_customer_id.presence || begin
      id = Sales::StripeCustomerService.new(quote: @proposal).ensure!
      @proposal.update!(stripe_customer_id: id)
      id
    end
  end

  # One signature per proposal and per wording. A customer who comes back to
  # pay is signing the same contract they already signed, and the audit is
  # supposed to show a contract signed once — not once per visit.
  # The page splits both codes into one box per digit, and answers with them in
  # order. A single field is still accepted: without JavaScript the boxes are
  # plain inputs the customer tabs through, and that is what arrives.
  def submitted_access_code
    params[:access_code].presence || Array(params[:access_code_digits]).join
  end

  def submitted_phone_last4
    params[:phone_last4].presence || Array(params[:phone_last4_digits]).join
  end

  # The browser behind the payment, so the Meta Purchase sent once it is
  # confirmed can go as a website event.
  def remember_buyer_browser!
    @proposal.update_columns(client_ip: request.remote_ip, client_user_agent: request.user_agent) # rubocop:disable Rails/SkipsModelValidations
  end

  def sign_terms!(version_id)
    version = TermsVersion.find_by(id: version_id)
    raise Sales::TermsFetcherService::Unavailable, 'Recarregue a página para ler os termos antes de assinar' if version.blank?

    signed = @proposal.terms_acceptances.status_signed.find_by(terms_version: version)
    return signed if signed.present?

    acceptance = @proposal.terms_acceptances.create!(
      terms_version: version, status: :pending, kind: :signature, deadline_at: @proposal.reserved_until
    )
    acceptance.sign!(
      signer: { name: @proposal.prospect_name, email: @proposal.prospect_email, document: @proposal.prospect_document },
      ip_address: request.remote_ip,
      user_agent: request.user_agent
    )
  end

  def checkout_urls
    {
      success: sales_proposal_checkout_url(@proposal.public_token, retorno: 'assinatura', host: public_host),
      cancel: sales_proposal_checkout_url(@proposal.public_token, host: public_host)
    }
  end

  def public_host
    ENV.fetch('FRONTEND_URL', request.base_url)
  end

  def load_checkout_data
    @monthly_charge = Sales::CheckoutService.monthly_charge_for(@proposal)
    @pix_available = Sales::CheckoutService.offers?('pix', @proposal.billing_cycle)
    @pix_discount = Sales::CheckoutService.pix_discount_for(@proposal.billing_cycle)
    @boleto_available = @proposal.boleto_available?
    @card_recurring_available = @proposal.card_recurring_available?
    @installments = Sales::CheckoutService.installments_for(@proposal.billing_cycle)
    @terms_version = Sales::TermsFetcherService.new.perform
  end

  def render_checkout_error(message)
    @items = @proposal.items
    @contract = signed_contract
    load_payment_states
    load_checkout_data if @subscription_state == :pending
    render :checkout, status: :unprocessable_entity, locals: { error: message }
  rescue Sales::TermsFetcherService::Unavailable => e
    @terms_error = e.message
    render :checkout, status: :unprocessable_entity, locals: { error: message }
  end

  def details_params
    params.require(:proposal).permit(:name, :company_name, :email, :phone, :document, :billing_name, :company_document)
  end

  def set_proposal
    @proposal = SalesQuote.find_by!(public_token: params[:token])
  end

  # A cancelled proposal (by hand, or because another one of the deal was paid)
  # takes no more steps nor payments, whatever page the link lands on.
  def reject_cancelled
    render :closed, status: :gone if @proposal.cancelled?
  end

  def require_unlock
    return if session[unlocked_key]

    render :locked, locals: { error: nil }
  end

  def unlocked_key
    "sales_proposal_#{@proposal.id}_unlocked"
  end

  # Six digits and four phone digits are ten million combinations, which is only
  # safe while guessing stays slow. The counter lives in Redis rather than in
  # the Rails cache because that one is a null store in some environments — a
  # rate limit that silently counts nothing is worse than none at all.
  def rate_limited?
    Redis::Alfred.get(attempts_key).to_i >= ATTEMPT_LIMIT
  end

  def register_attempt
    attempts = Redis::Alfred.incr(attempts_key)
    Redis::Alfred.with { |conn| conn.expire(attempts_key, ATTEMPT_WINDOW.to_i) } if attempts == 1
  end

  def attempts_key
    "sales_proposal_attempts/#{@proposal.id}/#{request.remote_ip}"
  end
end
