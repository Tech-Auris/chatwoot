# The public page of a commercial offer (CommercialOffer), at /oferta/:token.
# No login, like the renewal page: the commercial team shares the link on
# WhatsApp with whoever pays.
#
# One page, in steps: what the offer brings and what it costs by payment
# method, "li e concordo" with the terms (a TermsAcceptance kept on the
# account), the payment (Sales::CommercialOfferCheckoutService) and the
# confirmation. An offer given away in full is confirmed by accepting the terms.
class Sales::OffersController < ActionController::Base
  layout 'sales_proposal'

  before_action :set_offer
  before_action :require_open, except: [:show]

  def show
    load_page
    render :show
  end

  def accept
    return render_page('Marque "li e concordo" para continuar.') unless params[:accept_terms] == '1'

    sign_terms!
    @offer.update!(terms_accepted_at: Time.current)
    Sales::CommercialOfferCheckoutService.new(offer: @offer, payment_method: nil).perform if @offer.free?
    redirect_to sales_offer_path(@offer.public_token)
  rescue Sales::TermsFetcherService::Unavailable => e
    render_page(e.message)
  end

  def pay
    Sales::CommercialOfferCheckoutService.new(offer: @offer, payment_method: params[:payment_method], installments: params[:installments]).perform
    redirect_to sales_offer_path(@offer.public_token)
  rescue Sales::CommercialOfferCheckoutService::Error => e
    render_page(e.message)
  end

  private

  def set_offer
    @offer = CommercialOffer.find_by!(public_token: params[:token])
  end

  def require_open
    redirect_to sales_offer_path(@offer.public_token) unless @offer.open?
  end

  def load_page
    @terms_url = GlobalConfig.get('SALES_TERMS_URL')['SALES_TERMS_URL'].presence || Sales::TermsFetcherService::DEFAULT_URL
    @consultant_url = Billing::RenewalNoticeMessageBuilder.consultant_url
  end

  def render_page(error)
    load_page
    render :show, status: :unprocessable_entity, locals: { error: error }
  end

  def sign_terms!
    version = Sales::TermsFetcherService.new.perform
    TermsAcceptance.create!(terms_version: version, account: @offer.account, kind: :signature, status: :pending)
                   .sign!(signer: signer, ip_address: request.remote_ip, user_agent: request.user_agent)
  end

  # Who answers for the account: the proposal it was born from, or its
  # administrator.
  def signer
    quote = @offer.account.account_subscription&.sales_quote
    return { name: quote.prospect_name, email: quote.prospect_email, document: quote.prospect_document } if quote&.prospect_email.present?

    account_signer
  end

  def account_signer
    account = @offer.account
    admin = account.administrators.first
    { name: account.name_owner.presence || admin&.name || account.name, email: account.email_contact.presence || admin&.email }
  end
end
