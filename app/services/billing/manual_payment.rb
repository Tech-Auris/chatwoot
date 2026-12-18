# Opens the charge of something an existing customer pays by hand: PIX à
# vista on Banco Inter (a dynamic cob) or card on AsaaS (1x is a single charge,
# more parcels an instalment book). Used by the upgrade of Minha assinatura
# (UpgradeOrder) and by the commercial offer (CommercialOffer), both of which
# carry `charge_amount` and `installments` and keep the provider's ids.
class Billing::ManualPayment
  class Error < StandardError; end

  PIX_DESCRIPTION_MAX_LENGTH = 140

  def initialize(account:)
    @account = account
  end

  # The cob lives as long as the record waits, so an unpaid PIX expires with it.
  def open_pix!(record, txid_prefix:, description:, expires_in:)
    inter = Integrations::Inter::Client.new
    pix_key = GlobalConfig.get('INTER_PIX_KEY')['INTER_PIX_KEY'].to_s.strip
    raise Integrations::Inter::Client::Error, 'PIX indisponível' unless inter.configured? && pix_key.present?

    txid = "#{txid_prefix}#{record.id}".ljust(30, SecureRandom.alphanumeric(30))[0, 30]
    response = inter.create_cob(txid: txid, value_cents: record.charge_amount, pix_key: pix_key,
                                description: description[0, PIX_DESCRIPTION_MAX_LENGTH],
                                debtor: debtor, expiration_seconds: expires_in.to_i)
    record.update!(inter_txid: response['txid'].presence || txid, inter_pix_payload: response['pixCopiaECola'])
  end

  def open_asaas!(record, description:)
    asaas = Integrations::Asaas::Client.new
    customer_id = asaas_customer_id(asaas)
    due_date = Time.zone.today + Sales::CheckoutService::FIRST_DUE_DATE_DAYS

    if record.installments == 1
      charge = asaas.create_payment(customer_id: customer_id, billing_type: 'CREDIT_CARD', value_cents: record.charge_amount,
                                    due_date: due_date, description: description)
      return record.update!(asaas_installment_id: charge['id'], asaas_invoice_url: charge['invoiceUrl'])
    end

    installment = asaas.create_installment(customer_id: customer_id, billing_type: 'CREDIT_CARD', total_value_cents: record.charge_amount,
                                           installment_count: record.installments, due_date: due_date, description: description)
    first = asaas.list_installment_payments(installment['id']).min_by { |payment| payment['dueDate'].to_s }
    record.update!(asaas_installment_id: installment['id'], asaas_invoice_url: first && first['invoiceUrl'])
  end

  # Takes an unpaid AsaaS charge down, so a late card payment has nowhere to
  # land.
  def self.remove_asaas!(record)
    asaas = Integrations::Asaas::Client.new
    record.installments == 1 ? asaas.delete_payment(record.asaas_installment_id) : asaas.delete_installment(record.asaas_installment_id)
  rescue Integrations::Asaas::Client::Error => e
    Rails.logger.info("[manual payment] asaas charge #{record.asaas_installment_id} not removed: #{e.message}")
  end

  private

  attr_reader :account

  def quote
    account.account_subscription&.sales_quote
  end

  def asaas_customer_id(asaas)
    raise Error, 'Cadastro sem CPF/CNPJ para o cartão. Fale com o comercial.' if quote.nil?
    return quote.asaas_customer_id if quote.asaas_customer_id.present?

    existing = asaas.find_customer(cpf_cnpj: debtor[:document])
    return existing['id'] if existing.is_a?(Hash) && existing['id'].present?

    asaas.create_customer(name: debtor[:name], email: quote.prospect_email, cpf_cnpj: debtor[:document], phone: quote.prospect_phone)['id']
  end

  def debtor
    return { document: nil, name: account.name } if quote.nil?

    { document: quote.company_document.presence || quote.prospect_document,
      name: quote.billing_name.presence || quote.company_name.presence || quote.prospect_name }
  end
end
