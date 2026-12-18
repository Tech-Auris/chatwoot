require 'rails_helper'

RSpec.describe 'Public renewal page', type: :request do
  let(:account) { create(:account, name: 'Clínica Cinco', stripe_customer_id: 'cus_1') }
  let(:quote) do
    create(:sales_quote, status: :converted, billing_cycle: :annual, account: account, prospect_name: 'Maria Souza',
                         prospect_email: 'maria@clinica.com.br')
  end
  let(:renewal) { create(:license_renewal, account: account, sales_quote: quote, due_on: Date.current + 10, amount: 900_000) }
  let(:path) { "/renovacao/#{renewal.public_token}" }
  let(:contract_params) do
    { person_type: 'pj', razao_social: 'Clínica Cinco Ltda', cnpj: '11.222.333/0001-81', nome: 'Maria Souza', cpf: '529.982.247-25',
      email: 'maria@clinica.com.br', whatsapp: '61981402211', cep: '70000-000', logradouro: 'Rua A', numero: '1',
      bairro: 'Centro', cidade: 'Brasília', uf: 'DF', payment_method: 'card' }
  end

  def sign_sale_contract
    create(:sales_contract, sales_quote: quote, status: :signed, signed_at: 1.year.ago)
  end

  before do
    stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL)
      .to_return(status: 200, body: '<html><body><h1>Termos</h1><p>Conteúdo dos termos.</p></body></html>')
  end

  it 'shows the amount, the due date and the way to talk to the consultant without a login' do
    get path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Renovação da licença', 'Clínica Cinco', 'R$ 9.000,00', 'Fale com o consultor')
  end

  describe 'the "Como você pode pagar" preview' do
    def preview
      Nokogiri::HTML(response.body).at_css('[data-test-id="renewal-payment-preview"]')
    end

    it 'shows each payment option with what it charges before the terms' do
      get path

      expect(preview.text.squish).to include('Cartão de crédito sem juros', '12x de R$ 750,00', 'total R$ 9.000,00',
                                             'PIX à vista', '10% de desconto', 'de R$ 9.000,00 por', 'R$ 8.100,00',
                                             'Nada é cobrado antes disso')
      expect(preview.text).not_to include('Boleto parcelado', 'Cartão de crédito recorrente')
      expect(response.body).to include('R$ 9.000,00')
    end

    it 'adds the boleto and the recurring card once the consultant released them' do
      renewal.update!(boleto_enabled_at: Time.current, card_recurring_enabled_at: Time.current)

      get path

      expect(preview.text).to include('Boleto parcelado', 'Cartão de crédito recorrente')
    end

    it 'uses the amount the consultant negotiated' do
      renewal.update!(amount_override: 600_000)

      get path

      expect(preview.text.squish).to include('12x de R$ 500,00', 'total R$ 6.000,00', 'R$ 5.400,00')
    end

    it 'leaves the payment step alone once the terms are accepted' do
      renewal.update!(terms_accepted_at: Time.current)

      get path

      expect(preview).to be_nil
    end

    it 'is not shown on a paid or a cancelled renewal' do
      renewal.update!(status: :cancelled)
      get path
      expect(preview).to be_nil

      renewal.update!(status: :paid, paid_at: Time.current)
      get path
      expect(preview).to be_nil
    end
  end

  it 'answers 404 for an unknown link' do
    get '/renovacao/nope'

    expect(response).to have_http_status(:not_found)
  end

  context 'when the customer signed the contract through the hiring area' do
    before { sign_sale_contract }

    it 'records "li e concordo" and opens the payment, with boleto only once the consultant releases it' do
      post "#{path}/aceite", params: { accept_terms: '1' }
      follow_redirect!

      expect(renewal.reload.terms_accepted_at).to be_present
      expect(TermsAcceptance.status_signed.where(account: account).count).to eq(1)
      expect(response.body).to include('2. Pagamento', 'PIX à vista', '10% de desconto', 'R$ 8.100,00', 'Cartão de crédito em 12x')
      expect(response.body).not_to include('Boleto em 12x')

      renewal.update!(boleto_enabled_at: Time.current)
      get path
      expect(response.body).to include('Boleto em 12x')
    end

    it 'asks to tick "li e concordo"' do
      post "#{path}/aceite"

      expect(response).to have_http_status(:unprocessable_entity)
      expect(renewal.reload.terms_accepted_at).to be_nil
    end

    it 'opens the AsaaS payment of the card' do
      renewal.update!(terms_accepted_at: Time.current)
      checkout = instance_double(Billing::RenewalCheckoutService, perform: 'https://asaas.com/i/1')
      allow(Billing::RenewalCheckoutService).to receive(:new).and_return(checkout)

      post "#{path}/pagamento", params: { payment_method: 'card' }

      expect(response).to redirect_to(path)
      expect(Billing::RenewalCheckoutService).to have_received(:new).with(hash_including(renewal: renewal, payment_method: 'card'))
    end
  end

  context 'when the customer never signed through the hiring area' do
    before { renewal.update!(terms_accepted_at: Time.current) }

    it 'asks for the contract data before the payment' do
      get path

      expect(response.body).to include('Gerar contrato')
      expect(response.body).not_to include('2. Pagamento')
    end

    it 'generates the renewal contract on Autentique' do
      contract = create(:sales_contract, sales_quote: nil, account: account, license_renewal: renewal)
      service = instance_double(Billing::RenewalContractService)
      allow(Billing::RenewalContractService).to receive(:new).and_return(service)
      allow(service).to receive(:perform) { renewal.update!(sales_contract: contract) }
      allow(Sales::ContractStatusService).to receive(:new) { |record| instance_double(Sales::ContractStatusService, refresh!: record) }

      post "#{path}/contrato", params: { contract: contract_params }
      follow_redirect!

      expect(response.body).to include('Assinar contrato', 'Já assinei, verificar')
    end

    it 'refuses to pay before the contract is signed' do
      post "#{path}/pagamento", params: { payment_method: 'pix' }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('Assine o contrato antes de pagar')
    end
  end

  it 'confirms a paid renewal' do
    renewal.update!(status: :paid, paid_at: Time.current)

    get path

    expect(response.body).to include('Renovação confirmada')
  end
end
