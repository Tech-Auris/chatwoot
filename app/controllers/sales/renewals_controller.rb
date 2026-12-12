# The public renewal page of a license period (LicenseRenewal), at
# /renovacao/:token. No login, like the proposal: the front desk shares the link
# on WhatsApp with whoever pays, who may have no user on the platform.
#
# One page, in steps: what renews and for how much (Billing::RenewalPricing),
# the contract and the terms (a new signature on Autentique when
# Billing::RenewalContractRequirement asks for it, "li e concordo" otherwise),
# the payment (Billing::RenewalCheckoutService) and the confirmation.
class Sales::RenewalsController < ActionController::Base
  layout 'sales_proposal'

  before_action :set_renewal
  before_action :require_open, except: [:show, :payment_return]

  def show
    refresh_contract
    load_page
    render :show
  end

  # "Li e concordo" with the contract and the terms of use: a TermsAcceptance
  # of the version in force, kept on the account.
  def accept
    return render_page('Marque "li e concordo" para continuar.') unless params[:accept_terms] == '1'

    sign_terms!
    @renewal.update!(terms_accepted_at: Time.current)
    redirect_to sales_renewal_path(@renewal.public_token)
  rescue Sales::TermsFetcherService::Unavailable => e
    render_page(e.message)
  end

  def generate_contract
    @form = Sales::ContractForm.new(contract_params)
    return render_page(nil) unless @form.valid?

    Billing::RenewalContractService.new(renewal: @renewal, form: @form).perform
    @renewal.account.update!(Sales::ContractForm.billing_contact(@form.data))
    redirect_to sales_renewal_path(@renewal.public_token)
  rescue Billing::RenewalContractService::Error => e
    render_page("Não foi possível gerar o contrato: #{e.message}")
  end

  def verify_contract
    redirect_to sales_renewal_path(@renewal.public_token)
  end

  def pay
    url = Billing::RenewalCheckoutService.new(renewal: @renewal, payment_method: params[:payment_method], urls: checkout_urls).perform
    return redirect_to url, allow_other_host: true if url.present? && params[:payment_method] == 'card_recurring'

    redirect_to sales_renewal_path(@renewal.public_token)
  rescue Billing::RenewalCheckoutService::Error => e
    render_page(e.message)
  end

  # Back from the Stripe checkout: the webhook confirms the payment.
  def payment_return
    redirect_to sales_renewal_path(@renewal.public_token)
  end

  private

  def set_renewal
    @renewal = LicenseRenewal.find_by!(public_token: params[:token])
  end

  def require_open
    redirect_to sales_renewal_path(@renewal.public_token) unless @renewal.open?
  end

  def refresh_contract
    contract = @renewal.sales_contract
    Sales::ContractStatusService.new(contract).refresh! if contract&.status_awaiting_signature?
  end

  def load_page
    @pricing = Billing::RenewalPricing.new(@renewal)
    @requirement = Billing::RenewalContractRequirement.new(@renewal)
    @contract = @renewal.sales_contract unless @renewal.sales_contract&.status_cancelled?
    @form ||= renewal_contract_form
    @consultant_url = Billing::RenewalNoticeMessageBuilder.consultant_url
    @terms_url = GlobalConfig.get('SALES_TERMS_URL')['SALES_TERMS_URL'].presence || Sales::TermsFetcherService::DEFAULT_URL
    @last_contract_url = @requirement.last_signed_contract&.signing_url
  end

  def render_page(error)
    load_page
    render :show, status: :unprocessable_entity, locals: { error: error }
  end

  def sign_terms!
    version = Sales::TermsFetcherService.new.perform
    signer = terms_signer
    TermsAcceptance.create!(terms_version: version, account: @renewal.account, kind: :signature, status: :pending)
                   .sign!(signer: signer, ip_address: request.remote_ip, user_agent: request.user_agent)
  end

  # Who answers for the account: the data of the renewal's contract, the
  # proposal, or the account's administrator.
  def terms_signer
    data = @renewal.sales_contract&.data
    return { name: data['nome'], email: data['email'], document: data['cpf'] } if data.present?

    quote = @renewal.sales_quote
    return { name: quote.prospect_name, email: quote.prospect_email, document: quote.prospect_document } if quote&.prospect_email.present?

    account_signer
  end

  def account_signer
    account = @renewal.account
    admin = account.administrators.first
    { name: account.name_owner.presence || admin&.name || account.name, email: account.email_contact.presence || admin&.email }
  end

  def renewal_contract_form
    previous = @renewal.sales_contract&.data.presence || @requirement.last_signed_contract&.data
    return Sales::ContractForm.new(previous.slice(*Sales::ContractForm.attribute_names)) if previous.present?

    quote = @renewal.sales_quote
    return Sales::ContractForm.new(person_type: 'pj') if quote.nil?

    Sales::ContractForm.new(person_type: 'pj', razao_social: quote.billing_name, cnpj: quote.company_document, nome: quote.prospect_name,
                            cpf: quote.prospect_document, email: quote.prospect_email, whatsapp: quote.prospect_phone)
  end

  def contract_params
    fields = %i[person_type razao_social cnpj nome cpf email whatsapp payment_method financeiro_nome financeiro_whatsapp financeiro_email] +
             Sales::ContractForm::ADDRESS_FIELDS
    params.require(:contract).permit(*fields)
  end

  def checkout_urls
    host = ENV.fetch('FRONTEND_URL', request.base_url)
    { success: sales_renewal_payment_return_url(@renewal.public_token, host: host),
      cancel: sales_renewal_url(@renewal.public_token, host: host) }
  end
end
