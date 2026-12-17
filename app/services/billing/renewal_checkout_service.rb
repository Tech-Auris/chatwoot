# Opens the payment the customer picked on the renewal page
# (Sales::RenewalsController):
#
#   * PIX à vista with the cycle's discount: a dynamic cob on Banco Inter,
#     shown on the page as a QR code;
#   * card in as many interest-free parcels as the months of the cycle, or a
#     boleto book when the consultant released it: an AsaaS instalment, opened
#     in a new tab;
#   * recurring card, when the consultant released it: a Stripe Checkout
#     subscription charged every month, like the sale (Sales::CardRecurringPricing).
#
# The amount and the method are frozen on the period from here, so the charge
# matches what the customer saw. Picking another method takes down the AsaaS
# book left open. The payment is confirmed by each provider's webhook
# (Billing::RegisterRenewalPaymentService).
class Billing::RenewalCheckoutService
  class Error < StandardError; end

  PIX_DESCRIPTION_MAX_LENGTH = 140

  def initialize(renewal:, payment_method:, urls: {})
    @renewal = renewal
    @payment_method = payment_method.to_s
    @urls = urls
  end

  # Returns the URL to send the customer to, or nil when the payment is shown
  # on the page (PIX).
  def perform
    ensure_available!
    return reuse_open_payment if same_payment_open?

    discard_open_asaas_installment
    renewal.update!(amount: pricing.total, payment_method: payment_method, inter_txid: nil, inter_pix_payload: nil,
                    asaas_installment_id: nil, asaas_invoice_url: nil, stripe_checkout_session_id: nil)
    open_payment!
  rescue Integrations::Inter::Client::Error, Integrations::Asaas::Client::Error, Integrations::Stripe::Client::Error => e
    raise Error, "Não foi possível abrir o pagamento: #{e.message}"
  end

  private

  attr_reader :renewal, :payment_method, :urls

  def pricing
    @pricing ||= Billing::RenewalPricing.new(renewal)
  end

  def ensure_available!
    raise Error, 'Esta renovação não está em aberto' unless renewal.open?
    raise Error, 'Forma de pagamento indisponível' unless available?
    raise Error, 'Assine o contrato antes de pagar' unless Billing::RenewalContractRequirement.new(renewal).satisfied?

    contract = renewal.sales_contract
    raise Error, 'A forma de pagamento é a do contrato assinado' if contract&.status_signed? && contract.payment_method != payment_method
  end

  def available?
    case payment_method
    when 'pix', 'card' then true
    when 'boleto' then renewal.boleto_available?
    when 'card_recurring' then renewal.card_recurring_available?
    else false
    end
  end

  def same_payment_open?
    renewal.payment_method == payment_method && (renewal.inter_pix_payload.present? || renewal.asaas_invoice_url.present?)
  end

  def reuse_open_payment
    payment_method == 'pix' ? nil : renewal.asaas_invoice_url
  end

  def open_payment!
    case payment_method
    when 'pix' then open_pix!
    when 'card_recurring' then open_card_recurring!
    else open_asaas!(payment_method == 'boleto' ? 'BOLETO' : 'CREDIT_CARD')
    end
  end

  def open_pix! # rubocop:disable Metrics/AbcSize
    inter = Integrations::Inter::Client.new
    pix_key = GlobalConfig.get('INTER_PIX_KEY')['INTER_PIX_KEY'].to_s.strip
    raise Integrations::Inter::Client::Error, 'PIX indisponível' unless inter.configured? && pix_key.present?

    txid = "aurisren#{renewal.id}".ljust(30, SecureRandom.alphanumeric(30))[0, 30]
    response = inter.create_cob(txid: txid, value_cents: pricing.pix_amount, pix_key: pix_key, debtor: debtor,
                                description: "Renovação Auris #{renewal.due_on.strftime('%m/%Y')}"[0, PIX_DESCRIPTION_MAX_LENGTH],
                                expiration_seconds: 7.days.to_i)
    renewal.update!(inter_txid: response['txid'].presence || txid, inter_pix_payload: response['pixCopiaECola'])
    nil
  end

  def open_asaas!(billing_type)
    asaas = Integrations::Asaas::Client.new
    installment = asaas.create_installment(customer_id: asaas_customer_id(asaas), billing_type: billing_type, total_value_cents: pricing.total,
                                           installment_count: pricing.installments,
                                           due_date: Time.zone.today + Sales::CheckoutService::FIRST_DUE_DATE_DAYS,
                                           description: "Renovação Auris #{renewal.due_on.strftime('%m/%Y')}")
    first = asaas.list_installment_payments(installment['id']).min_by { |payment| payment['dueDate'].to_s }
    renewal.update!(asaas_installment_id: installment['id'], asaas_invoice_url: first && first['invoiceUrl'])
    renewal.asaas_invoice_url
  end

  def open_card_recurring!
    raise Error, 'Conta sem cliente do Stripe. Fale com o consultor.' if renewal.account.stripe_customer_id.blank?

    session = Integrations::Stripe::Client.new.create_checkout_session(
      customer_id: renewal.account.stripe_customer_id, urls: urls, max_installments: 1,
      line_items: [{ quantity: 1, price_data: { currency: 'brl', unit_amount: pricing.installment_amount,
                                                product_data: { name: "#{BrandName.current} — renovação #{renewal.customer_name}" },
                                                recurring: { interval: 'month' } } }],
      mode: 'subscription', metadata: { license_renewal_id: renewal.id },
      subscription_data: { metadata: { license_renewal_id: renewal.id } }
    )
    renewal.update!(stripe_checkout_session_id: session.id)
    session.url
  end

  # A customer who comes back to change how they pay leaves an instalment
  # behind; taking it down keeps one live charge per period.
  def discard_open_asaas_installment
    return if renewal.asaas_installment_id.blank?

    Integrations::Asaas::Client.new.delete_installment(renewal.asaas_installment_id)
  rescue Integrations::Asaas::Client::Error => e
    Rails.logger.info("[renewal] asaas installment #{renewal.asaas_installment_id} not removed: #{e.message}")
  end

  def asaas_customer_id(asaas) # rubocop:disable Metrics/AbcSize
    return quote.asaas_customer_id if quote&.asaas_customer_id.present?
    raise Error, 'Cadastro sem CPF/CNPJ para o cartão. Fale com o consultor.' if payer[:document].blank?

    existing = asaas.find_customer(cpf_cnpj: payer[:document])
    return existing['id'] if existing.is_a?(Hash) && existing['id'].present?

    asaas.create_customer(name: payer[:name], email: payer[:email], cpf_cnpj: payer[:document], phone: payer[:phone])['id']
  end

  def debtor
    payer.slice(:document, :name)
  end

  # Who pays: the contract the customer signed on the renewal, or the sale.
  def payer
    @payer ||= if contract_data.present? then contract_payer
               elsif quote then quote_payer
               else
                 { document: nil, name: renewal.account.name }
               end
  end

  def contract_payer
    pf = contract_data['person_type'] == 'pf'
    { document: pf ? contract_data['cpf'] : contract_data['cnpj'], name: pf ? contract_data['nome'] : contract_data['razao_social'],
      email: contract_data['email'], phone: contract_data['whatsapp'] }
  end

  def quote_payer
    { document: quote.company_document.presence || quote.prospect_document,
      name: quote.billing_name.presence || quote.company_name.presence || quote.prospect_name,
      email: quote.prospect_email, phone: quote.prospect_phone }
  end

  def contract_data
    renewal.sales_contract&.data || {}
  end

  def quote
    renewal.sales_quote
  end
end
