require 'rails_helper'

RSpec.describe 'Hiring records API', type: :request do
  let(:legal) { create(:super_admin, super_admin_role: SuperAdmin::LEGAL_ROLE) }
  let(:headers) { { api_access_token: legal.access_token.token } }
  let(:account) { create(:account, name: 'Clínica Leger') }
  let(:quote) do
    create(:sales_quote, account: account, status: :converted, prospect_name: 'Ana Souza', prospect_email: 'ana@leger.com.br',
                         company_name: 'Clínica Leger', prospect_document: '529.982.247-25', billing_cycle: :annual,
                         payment_method: :card, total_amount: 1_076_400, subtotal_amount: 1_076_400,
                         asaas_installment_id: 'ins_123', stripe_customer_id: 'cus_quote')
  end
  let(:version) { create(:terms_version, content: '<p>Cláusula 1</p>') }
  # A sale's acceptance is saved with the proposal only: account_id stays empty.
  let!(:acceptance) do
    create(:terms_acceptance, terms_version: version, sales_quote: quote, status: :signed, signer_name: 'Ana Souza',
                              signer_email: 'ana@leger.com.br', signer_document: '529.982.247-25', signed_at: Time.zone.parse('2026-12-01 13:00'),
                              ip_address: '200.1.2.3', user_agent: 'Mozilla/5.0')
  end
  let(:asaas) { instance_double(Integrations::Asaas::Client) }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }
  let(:autentique) { instance_double(Integrations::Autentique::Client) }

  before do
    allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    allow(Integrations::Autentique::Client).to receive(:new).and_return(autentique)
  end

  describe 'access' do
    it 'answers the legal, commercial and financial roles and the full super admin' do
      [SuperAdmin::LEGAL_ROLE, SuperAdmin::COMMERCIAL_ROLE, SuperAdmin::FINANCIAL_ROLE, nil].each do |role|
        user = create(:super_admin, super_admin_role: role)
        get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id },
                                                             headers: { api_access_token: user.access_token.token }, as: :json
        expect(response).to have_http_status(:success), "role #{role.inspect}"
      end
    end

    it 'refuses clinic administrators, agents and anonymous requests' do
      admin = create(:user, account: account, role: :administrator)
      agent = create(:user, account: account, role: :agent)

      [admin, agent].each do |user|
        get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id },
                                                             headers: { api_access_token: user.access_token.token }, as: :json
        expect(response).to have_http_status(:forbidden)
      end

      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'has no route that writes' do
      routes = Rails.application.routes.routes.select { |route| route.path.spec.to_s.include?('contracting_record') }

      expect(routes.map(&:verb).uniq).to eq(['GET'])
    end
  end

  describe 'access log' do
    it 'records who read what, before answering' do
      expect do
        get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, headers: headers, as: :json
      end.to change(CommercialRecordAccess, :count).by(1)

      expect(CommercialRecordAccess.last).to have_attributes(user_id: legal.id, role: 'legal', action: 'legal', account_id: account.id)
    end

    it 'never stores the search term' do
      get '/api/v1/super_admin/contracting_records/search', params: { q: '529.982.247-25' }, headers: headers, as: :json

      expect(CommercialRecordAccess.last.attributes.values.compact.map(&:to_s)).not_to include(a_string_including('529'))
    end

    it 'refuses the read when the log cannot be written' do
      allow(CommercialRecordAccess).to receive(:create!).and_raise(ActiveRecord::StatementInvalid)

      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, headers: headers, as: :json

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).not_to have_key('acceptances')
    end
  end

  describe 'GET search' do
    it 'finds the account and the proposal by document, name or id' do
      get '/api/v1/super_admin/contracting_records/search', params: { q: '52998224725' }, headers: headers, as: :json
      expect(response.parsed_body['quotes'].pluck('id')).to eq([quote.id])
      expect(response.parsed_body['accounts'].pluck('id')).to eq([account.id])

      get '/api/v1/super_admin/contracting_records/search', params: { q: 'leger' }, headers: headers, as: :json
      expect(response.parsed_body['accounts'].pluck('name')).to eq(['Clínica Leger'])
      expect(response.body).not_to include('529.982.247-25')
    end
  end

  describe 'GET legal' do
    it 'shows the sale acceptance of the account even with no account on it' do
      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, headers: headers, as: :json

      row = response.parsed_body['acceptances'].sole
      expect(row).to include('id' => acceptance.id, 'origin' => 'venda', 'status' => 'signed', 'signer_name' => 'Ana Souza',
                             'signer_document' => '529.982.247-25', 'ip_address' => '200.1.2.3', 'user_agent' => 'Mozilla/5.0',
                             'signed_at' => '2026-12-01T10:00:00-03:00')
      expect(row['terms_version']).to include('content_hash' => version.content_hash, 'document_date' => '2026-09-03')
      expect(row['terms_version']).not_to have_key('content')
      expect(response.parsed_body).not_to have_key('notice')
    end

    it 'says there is no acceptance instead of guessing one' do
      other = create(:account)

      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: other.id }, headers: headers, as: :json

      expect(response.parsed_body['acceptances']).to eq([])
      expect(response.parsed_body['notice']).to include('Sem aceite registrado')
    end

    it 'lists the contract signers from Autentique' do
      create(:sales_contract, sales_quote: quote, status: :signed, signed_at: 2.days.ago, autentique_document_id: 'doc-1')
      allow(autentique).to receive(:document).with('doc-1').and_return(
        'signatures' => [{ 'name' => 'Ana Souza', 'email' => 'ana@leger.com.br', 'action' => { 'name' => 'SIGN' },
                           'link' => { 'short_link' => 'https://assina.ae/secret' }, 'signed' => { 'created_at' => '2026-12-02T10:00:00Z' } }]
      )

      get '/api/v1/super_admin/contracting_records/legal', params: { quote_id: quote.id }, headers: headers, as: :json

      contract = response.parsed_body['contracts'].sole
      expect(contract['signers'].sole).to include('name' => 'Ana Souza', 'signed_at' => '2026-12-02T10:00:00Z')
      expect(contract['signed_pdf_available']).to be(true)
      expect(response.parsed_body['sources']).to eq('autentique' => 'ok')
      expect(response.body).not_to include('assina.ae')
    end

    it 'flags Autentique as unavailable and still answers from the database' do
      create(:sales_contract, sales_quote: quote, status: :signed, autentique_document_id: 'doc-1')
      allow(autentique).to receive(:document).and_raise(Integrations::Autentique::Client::ProviderUnavailable, 'timeout')

      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['sources']).to eq('autentique' => 'indisponivel')
      expect(response.parsed_body['contracts'].sole).to include('status' => 'signed', 'signers' => 'indisponivel')
    end

    it 'never returns tokens, access codes or raw contract data' do
      create(:sales_contract, sales_quote: quote, autentique_document_id: nil)

      get '/api/v1/super_admin/contracting_records/legal', params: { account_id: account.id }, headers: headers, as: :json

      expect(response.body).not_to include(quote.public_token, quote.access_code, 'signing_url', 'request_token', 'assina.ae')
    end
  end

  describe 'GET terms_text' do
    it 'returns the full text of the version accepted with the hash checked' do
      get '/api/v1/super_admin/contracting_records/terms_text', params: { acceptance_id: acceptance.id }, headers: headers, as: :json

      expect(response.parsed_body).to include('content' => '<p>Cláusula 1</p>', 'hash_matches' => true)
      expect(CommercialRecordAccess.last).to have_attributes(record_type: 'TermsAcceptance', record_id: acceptance.id)
    end
  end

  describe 'GET billing' do
    let(:invoice) do
      Stripe::Invoice.construct_from(
        id: 'in_1', number: 'A-1', status: 'paid', description: 'Tokens 2026-11', created: Time.zone.parse('2026-12-01').to_i,
        due_date: nil, total: 4_590, amount_paid: 4_590, amount_due: 0,
        lines: { object: 'list', data: [{ description: 'Tokens de IA', quantity: 3, amount: 4_590 }] }
      )
    end

    before do
      account.update!(stripe_customer_id: 'cus_account', billing_overdue_since: Time.zone.parse('2026-12-10 12:00'))
      create(:account_subscription, account: account, billing_cycle: 'annual', payment_method: 'card')
      TokenInvoice.create!(account: account, stripe_invoice_id: 'in_1', period: '2026-11', amount: 4_590, due_on: Date.new(2026, 12, 5),
                           items: [{ 'category' => 'audio', 'quantity' => 3, 'amount' => 4_590 }])
    end

    it 'joins the AsaaS instalments, the Stripe invoices and the token usage' do
      allow(asaas).to receive(:list_installment_payments).with('ins_123').and_return(
        [{ 'installmentNumber' => 1, 'dueDate' => '2026-12-05', 'value' => 897.0, 'status' => 'RECEIVED',
           'paymentDate' => '2026-12-04', 'billingType' => 'CREDIT_CARD', 'invoiceUrl' => 'https://asaas.com/i/secret' }]
      )
      allow(stripe).to receive(:list_invoices).with(customer_id: 'cus_account', limit: 100, starting_after: nil)
                                              .and_return(Stripe::ListObject.construct_from(data: [invoice], has_more: false))

      get '/api/v1/super_admin/contracting_records/billing', params: { account_id: account.id }, headers: headers, as: :json

      body = response.parsed_body
      expect(body['plan']).to include('billing_cycle' => 'annual', 'gateway' => 'AsaaS',
                                      'total' => { 'cents' => 1_076_400, 'formatted' => 'R$ 10.764,00' })
      expect(body['asaas_charges'].sole['payments'].sole).to include('number' => 1, 'status' => 'RECEIVED',
                                                                     'value' => { 'cents' => 89_700, 'formatted' => 'R$ 897,00' })
      expect(body['stripe_invoices'].sole['lines'].sole).to include('description' => 'Tokens de IA', 'quantity' => 3)
      expect(body['token_invoices'].sole['items'].sole).to include('category' => 'audio', 'quantity' => 3)
      expect(body['delinquency']).to include('overdue_since' => '2026-12-10T09:00:00-03:00')
      expect(body['sources']).to eq('asaas' => 'ok', 'stripe' => 'ok')
      expect(response.body).not_to include('asaas.com/i/secret')
    end

    it 'falls back to the database and flags AsaaS and Stripe when they fail' do
      quote.update!(asaas_installment_id: 'ins_123')
      SalesAsaasInstallmentPayment.create!(sales_quote: quote, asaas_payment_id: 'pay_1', asaas_installment_id: 'ins_123',
                                           installment_number: 1, amount_cents: 89_700, status: :received, due_date: Date.new(2026, 12, 5))
      allow(asaas).to receive(:list_installment_payments).and_raise(Integrations::Asaas::Client::ProviderUnavailable, 'timeout')
      allow(stripe).to receive(:list_invoices).and_raise(Integrations::Stripe::Client::ProviderUnavailable, 'timeout')

      get '/api/v1/super_admin/contracting_records/billing', params: { account_id: account.id }, headers: headers, as: :json

      body = response.parsed_body
      expect(response).to have_http_status(:success)
      expect(body['sources']).to eq('asaas' => 'indisponivel', 'stripe' => 'indisponivel')
      expect(body['stripe_invoices']).to eq('indisponivel')
      expect(body['asaas_charges'].sole).to include('status' => 'indisponivel')
      expect(body['asaas_charges'].sole['payments'].sole).to include('number' => 1, 'source' => 'registro_local')
    end

    it 'reads a charge paid at once as a single AsaaS payment' do
      quote.update!(asaas_installment_id: 'pay_9')
      allow(asaas).to receive(:payment).with('pay_9').and_return('dueDate' => '2026-12-05', 'value' => 10.5, 'status' => 'CONFIRMED')
      allow(stripe).to receive(:list_invoices).and_return(Stripe::ListObject.construct_from(data: [], has_more: false))

      get '/api/v1/super_admin/contracting_records/billing', params: { quote_id: quote.id }, headers: headers, as: :json

      expect(response.parsed_body['asaas_charges'].sole['payments'].sole).to include('number' => 1, 'status' => 'CONFIRMED')
    end
  end

  describe 'GET timeline' do
    it 'lists the proposal events in order on the Brasília clock, without metadata' do
      quote.events.create!(event: 'created', created_at: Time.zone.parse('2026-11-30 12:00'))
      quote.events.create!(event: 'payment_confirmed', metadata: { 'pix_payload' => 'secret' }, created_at: Time.zone.parse('2026-12-02 12:00'))

      get '/api/v1/super_admin/contracting_records/timeline', params: { account_id: account.id }, headers: headers, as: :json

      events = response.parsed_body['events']
      expect(events.pluck('event')).to eq(%w[created terms_accepted payment_confirmed])
      expect(events.first['at']).to eq('2026-11-30T09:00:00-03:00')
      expect(response.body).not_to include('secret')
    end
  end

  describe 'GET reservations' do
    let!(:expired) { create(:sales_quote, status: :reserved, reserved_until: 2.days.ago, prospect_document: '529.982.247-25') }
    let!(:signed_unpaid) { create(:sales_quote, status: :signed, billing_cycle: :monthly, payment_method: :pix, reserved_until: 3.days.from_now) }

    it 'filters by situation and stage, without CPF, access code or link' do
      get '/api/v1/super_admin/contracting_records/reservations', params: { situation: 'vencida' }, headers: headers, as: :json
      expect(response.parsed_body['reservations'].pluck('id')).to eq([expired.id])

      get '/api/v1/super_admin/contracting_records/reservations', params: { stage: 'aguardando_pagamento' }, headers: headers, as: :json
      row = response.parsed_body['reservations'].sole
      expect(row).to include('id' => signed_unpaid.id, 'situation' => 'ativa', 'payment_status' => 'aguardando_pagamento')
      expect(response.body).not_to include(signed_unpaid.access_code, signed_unpaid.public_token)

      get '/api/v1/super_admin/contracting_records/reservations', headers: headers, as: :json
      expect(response.body).not_to include('529.982.247-25')
    end
  end

  describe 'PDF links' do
    it 'hands out a link that downloads the proof and logs the link and the download apart' do
      get '/api/v1/super_admin/contracting_records/proof_link', params: { account_id: account.id }, headers: headers, as: :json
      expect(response.parsed_body['acceptance_id']).to eq(acceptance.id)
      url = URI.parse(response.parsed_body['url'])
      allow(Sales::ContractPdfService).to receive(:new).and_return(instance_double(Sales::ContractPdfService, to_pdf: '%PDF-1.4'))

      expect { get url.path }.to change(CommercialRecordAccess, :count).by(1)

      expect(response).to have_http_status(:success)
      expect(response.headers['Cache-Control']).to include('no-store')
      expect(response.body).to eq('%PDF-1.4')
      expect(CommercialRecordAccess.order(:id).last(3).map(&:action)).to eq(%w[proof_link acceptance_proof_link acceptance_proof_download])
    end

    it 'refuses a proof for a pending acceptance' do
      pending_one = create(:terms_acceptance, sales_quote: quote, status: :pending)

      get '/api/v1/super_admin/contracting_records/proof_link', params: { acceptance_id: pending_one.id }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'does not download from an expired, altered or orphaned link' do
      link = Sales::Records::DownloadLink.generate(user: legal, kind: 'acceptance_proof', record_id: acceptance.id, host: '')[:url]

      get "#{link}x"
      expect(response).to have_http_status(:gone)

      travel 16.minutes do
        get link
        expect(response).to have_http_status(:gone)
      end

      legal.update_columns(type: nil, super_admin_role: nil) # rubocop:disable Rails/SkipsModelValidations
      get link
      expect(response).to have_http_status(:forbidden)
    end

    it 'streams the signed contract from Autentique only' do
      contract = create(:sales_contract, sales_quote: quote, status: :signed, autentique_document_id: 'doc-1')
      allow(autentique).to receive(:document).with('doc-1').and_return('files' => { 'signed' => 'https://evil.example.com/file.pdf' })
      link = Sales::Records::DownloadLink.generate(user: legal, kind: 'contract_pdf', record_id: contract.id, host: '')[:url]

      get link
      expect(response).to have_http_status(:unprocessable_entity)

      signed_url = 'https://api.autentique.com.br/documentos/x/assinado.pdf'
      allow(autentique).to receive(:document).with('doc-1').and_return('files' => { 'signed' => signed_url })
      stub_request(:get, signed_url).to_return(status: 200, body: '%PDF-signed')

      get link
      expect(response.body).to eq('%PDF-signed')
    end
  end
end
