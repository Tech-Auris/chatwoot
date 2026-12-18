require 'rails_helper'

RSpec.describe 'Public commercial offer page', type: :request do
  let(:account) { create(:account, name: 'Clínica Cinco', stripe_customer_id: 'cus_1') }
  let(:quote) { create(:sales_quote, account: account, prospect_name: 'Maria Souza', prospect_email: 'maria@clinica.com.br') }
  let(:offer) { create(:commercial_offer, account: account) }
  let(:path) { "/oferta/#{offer.public_token}" }

  before do
    create(:account_subscription, account: account, sales_quote: quote, billing_cycle: 'semiannual')
    stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL)
      .to_return(status: 200, body: '<html><body><h1>Termos</h1><p>Conteúdo dos termos.</p></body></html>')
  end

  it 'shows the items, the discount and the amount by payment method without a login' do
    get path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Clínica Cinco', 'Canal extra', 'R$ 300,00', 'R$ 240,00', 'até 3x de R$ 80,00', 'R$ 234,00')
  end

  it 'records "li e concordo" and opens a PIX for the discounted amount' do
    inter = instance_double(Integrations::Inter::Client, configured?: true)
    allow(Integrations::Inter::Client).to receive(:new).and_return(inter)
    allow(inter).to receive(:create_cob).and_return('txid' => 'aurisofftx', 'pixCopiaECola' => '00020126580014br.gov.bcb.pix')
    InstallationConfig.where(name: 'INTER_PIX_KEY').first_or_create!(value: 'pix@auris.com.br')
    GlobalConfig.clear_cache

    post "#{path}/aceite", params: { accept_terms: '1' }
    post "#{path}/pagamento", params: { payment_method: 'pix' }
    follow_redirect!

    expect(TermsAcceptance.status_signed.where(account: account).count).to eq(1)
    expect(inter).to have_received(:create_cob).with(hash_including(value_cents: 23_400))
    expect(offer.reload).to have_attributes(payment_method: 'pix', charge_amount: 23_400, inter_txid: 'aurisofftx')
    expect(response.body).to include('Valor a pagar no PIX')
  end

  it 'refuses more parcels than the offer allows' do
    offer.update!(terms_accepted_at: Time.current)

    post "#{path}/pagamento", params: { payment_method: 'card', installments: 6 }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include('Parcele em até 3x')
  end

  it 'confirms an offer given away in full on the acceptance of the terms' do
    stripe = instance_double(Integrations::Stripe::Client, list_products: Struct.new(:data).new([]), list_subscriptions: [])
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    offer.update!(items: offer.items.map { |item| item.merge('amount' => 0) }, amount: 0, pix_amount: 0,
                  blocks: { 'recurring' => { 'amount' => 0, 'pix_amount' => 0, 'max_installments' => 3, 'months_remaining' => 3 } })

    post "#{path}/aceite", params: { accept_terms: '1' }
    follow_redirect!

    expect(offer.reload).to have_attributes(status: 'paid', paid_via: 'courtesy')
    expect(response.body).to include('Oferta confirmada')
  end

  it 'tells an expired offer changed nothing and takes no payment' do
    offer.update!(expires_at: 1.minute.ago, terms_accepted_at: Time.current)

    post "#{path}/pagamento", params: { payment_method: 'pix' }
    follow_redirect!

    expect(response.body).to include('Esta oferta não está mais disponível')
    expect(offer.reload.payment_method).to be_nil
  end
end
