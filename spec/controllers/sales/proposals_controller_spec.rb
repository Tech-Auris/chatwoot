require 'rails_helper'

RSpec.describe 'Public sales proposal', type: :request do
  let(:quote) do
    create(:sales_quote, prospect_phone: '+55 61 98140-2211', reserved_until: 5.days.from_now,
                         prospect_name: 'Maria Souza', prospect_email: 'maria@clinica.com.br',
                         prospect_document: '52998224725', company_name: 'Clínica Cinco')
  end
  # A proposal whose prospect has not filled anything in yet.
  let(:blank_quote) { create(:sales_quote, prospect_phone: '+55 61 98140-2211', reserved_until: 5.days.from_now) }
  let!(:item) { create(:sales_quote_item, sales_quote: quote, name: 'Plano Pro', unit_amount: 89_700) }

  # The attempt counter lives in Redis and survives between examples.
  before { Redis::Alfred.with { |conn| conn.keys('sales_proposal_attempts/*').each { |key| conn.del(key) } } }

  # A new session stands in for somebody who reached the URL without the code.
  def reset_session_by_reopening
    reset!
  end

  def unlock(code: quote.access_code, phone: '2211')
    post "/proposals/#{quote.public_token}/unlock", params: { access_code: code, phone_last4: phone }
  end

  # What the page itself sends: one field per digit, in order.
  def unlock_by_digits(code: quote.access_code, phone: '2211')
    post "/proposals/#{quote.public_token}/unlock",
         params: { access_code_digits: code.chars, phone_last4_digits: phone.chars }
  end

  describe 'GET /proposals/:token' do
    it 'shows a cancelled proposal as closed, before even asking for the code' do
      quote.update!(status: :cancelled)

      get "/proposals/#{quote.public_token}"

      expect(response).to have_http_status(:gone)
      expect(response.body).to include('Proposta encerrada')
      expect(response.body).not_to include('4 últimos dígitos')
    end

    it 'does not let a cancelled proposal reach the payment, even unlocked' do
      unlock
      quote.update!(status: :cancelled)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response).to have_http_status(:gone)
      expect(response.body).to include('Proposta encerrada')
    end

    # The prospect has no login, so the page asks for what the seller sent
    # before showing anything about the deal.
    it 'asks for the code before showing the proposal' do
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('4 últimos dígitos')
      expect(response.body).not_to include('Plano Pro')
    end

    # The brand is the logo on top; the heading is about the customer's own
    # proposal.
    it 'shows a logo instead of naming the brand in the heading' do
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('Sua proposta</h1>')
      expect(response.body).to include('/brand-assets/logo_auris.svg')
    end

    # The prospect is not a user of the product yet, so the sales flow carries a
    # mark of its own once one is configured.
    it 'carries the sales logo when there is one' do
      InstallationConfig.where(name: 'SALES_PROPOSAL_LOGO').first_or_create!(value: '/brand-assets/auris_sales_logo.png')
      GlobalConfig.clear_cache

      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('/brand-assets/auris_sales_logo.png')
    ensure
      InstallationConfig.where(name: 'SALES_PROPOSAL_LOGO').destroy_all
      GlobalConfig.clear_cache
    end

    it 'shows the proposal once unlocked' do
      unlock
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include(item.name)
      expect(response.body).to include('Reservado até')
      expect(response.body).to include('Condição reservada com sucesso')
    end

    # Whose number this is decides whether the customer can answer at all.
    it 'shows the beginning of the registered number, never the digits it asks for' do
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('(61) 98140-')
      expect(response.body).not_to include('2211')
    end

    # One box per digit, as the two-factor screen does.
    it 'asks for the code and the number one digit at a time' do
      get "/proposals/#{quote.public_token}"

      expect(response.body.scan('name="access_code_digits[]"').size).to eq(6)
      expect(response.body.scan('name="phone_last4_digits[]"').size).to eq(4)
    end

    it 'answers 404 for a token that does not exist' do
      get '/proposals/inventado'

      expect(response).to have_http_status(:not_found)
    end

    # An expired reservation does not close the page — it stops promising the
    # discounted conditions.
    it 'says the reservation lapsed instead of hiding the proposal' do
      quote.update!(reserved_until: 1.day.ago)
      unlock
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('A reserva venceu em')
    end
  end

  describe 'POST /proposals/:token/unlock' do
    it 'refuses the right code with the wrong phone digits' do
      unlock(phone: '9999')

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to include('não conferem')
    end

    it 'records that the prospect opened it, which nothing else can tell us' do
      expect { unlock }.to change { quote.events.where(event: 'opened_by_prospect').count }.by(1)
    end

    # Six digits plus four is only safe while guessing stays slow.
    it 'stops answering after too many attempts from the same address' do
      (Sales::ProposalsController::ATTEMPT_LIMIT + 1).times { unlock(code: '000000') }

      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include('Muitas tentativas')
    end
  end

  describe 'the details step' do
    let(:clickup_client) { instance_double(Integrations::Clickup::Client, configured?: true) }

    before do
      allow(Integrations::Clickup::Client).to receive(:new).and_return(clickup_client)
      allow(clickup_client).to receive(:set_custom_field)
      unlock
    end

    # The contract and the invoice need to know who the customer is, so the
    # summary only comes after the form.
    it 'asks for the data before showing the confirmation' do
      post "/proposals/#{blank_quote.public_token}/unlock",
           params: { access_code: blank_quote.access_code, phone_last4: '2211' }

      get "/proposals/#{blank_quote.public_token}"

      expect(response.body).to include('Confirme seus dados')
      expect(response.body).not_to include('Estas condições valem por')
    end

    # The clinic custom field is empty in ClickUp at this stage, so the prospect
    # is the one who tells us — it is what will name the account.
    it 'asks for the clinic name' do
      post "/proposals/#{blank_quote.public_token}/unlock",
           params: { access_code: blank_quote.access_code, phone_last4: '2211' }

      get "/proposals/#{blank_quote.public_token}"

      expect(response.body).to include('Nome da clínica')
      expect(response.body).to include('identificar a sua conta')
    end

    it 'shows the number already on file to be confirmed rather than asking again' do
      post "/proposals/#{blank_quote.public_token}/unlock",
           params: { access_code: blank_quote.access_code, phone_last4: '2211' }

      get "/proposals/#{blank_quote.public_token}"

      expect(response.body).to include(blank_quote.prospect_phone)
      expect(response.body).to include('Confirme se este é o número que você usa')
    end

    it 'moves on to the confirmation once the data is filled' do
      post "/proposals/#{quote.public_token}/details", params: {
        proposal: { name: 'Maria Souza', company_name: 'Clínica Cinco', email: 'maria@clinica.com.br',
                    phone: quote.prospect_phone, document: '52998224725' }
      }

      follow_redirect!
      expect(response.body).to include('Essa condição ficará disponível por')
      expect(response.body).to include(item.name)
    end

    it 'counts down to the reservation deadline and states what is at stake' do
      quote.update!(discount_amount: 10_950)
      post "/proposals/#{quote.public_token}/details", params: {
        proposal: { name: 'Maria', company_name: 'Clínica Cinco', email: 'maria@clinica.com.br',
                    phone: quote.prospect_phone, document: '52998224725' }
      }

      follow_redirect!
      expect(response.body).to include('Você garantiu')
      expect(response.body).to include('de desconto')
    end

    it 'refuses to take the data from someone who never unlocked the link' do
      reset_session_by_reopening

      post "/proposals/#{quote.public_token}/details", params: {
        proposal: { name: 'Invasor', company_name: 'Clínica X', email: 'x@y.com', phone: '+5511900000000', document: '000' }
      }

      expect(quote.reload.prospect_name).not_to eq('Invasor')
    end
  end

  # The proposal has one address and several states; opening it has to land on
  # the step that is still open.
  describe 'unlocking through the digit boxes' do
    it 'opens the proposal with the digits the page sends' do
      unlock_by_digits

      expect(response).to redirect_to(sales_proposal_path(quote.public_token))
    end

    it 'refuses the wrong digits like any other attempt' do
      unlock_by_digits(code: '000000')

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to include('não conferem')
    end
  end

  describe 'where the link lands' do
    before { unlock }

    it 'asks for the missing details first' do
      # Each proposal is unlocked on its own; this one is not the one the outer
      # setup opened.
      post "/proposals/#{blank_quote.public_token}/unlock",
           params: { access_code: blank_quote.access_code, phone_last4: '2211' }

      get "/proposals/#{blank_quote.public_token}"

      expect(response.body).to include('Confirme se este é o número que você usa')
    end

    it 'shows the plan while there is nothing signed' do
      get "/proposals/#{quote.public_token}"

      expect(response.body).to include('Prosseguir para assinatura')
    end

    # This is what sent a customer who had already signed back to the signature.
    it 'takes a signed pix sale to the payment page, where the PIX is' do
      quote.update!(status: :signed, payment_method: :pix)

      get "/proposals/#{quote.public_token}"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    # A Stripe checkout that was abandoned is finished from the payment page,
    # and the signature already on file is reused there.
    it 'takes a signed monthly card sale back to the payment page' do
      quote.update!(status: :signed, payment_method: :card, billing_cycle: :monthly)

      get "/proposals/#{quote.public_token}"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    # The AsaaS link stays open on the payment page, next to the tokens.
    it 'takes a signed instalment sale to the payment page' do
      quote.update!(status: :signed, payment_method: :card, billing_cycle: :annual)

      get "/proposals/#{quote.public_token}"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    # Paid, but the token card is still missing: the same page, with the
    # subscription marked as done.
    it 'takes a paid proposal without the token card back to the payment page' do
      quote.update!(status: :paid, payment_method: :pix)

      get "/proposals/#{quote.public_token}"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    it 'takes a paid proposal with the tokens settled to the tracking page' do
      quote.update!(status: :converted, payment_method: :pix, token_card_waived_at: Time.current)

      get "/proposals/#{quote.public_token}"

      expect(response).to redirect_to(sales_proposal_status_path(quote.public_token))
    end

    # A page left open in another tab must not start a second payment.
    it 'refuses a second payment of a proposal already paid' do
      quote.update!(status: :paid, payment_method: :pix)

      post "/proposals/#{quote.public_token}/pagamento", params: { payment_method: 'pix', accept_terms: '1' }

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
      expect(quote.reload.terms_acceptances).to be_empty
    end
  end

  # Terms and payment on one page: the monthly plan, and the long plans while
  # the contract step (Super Admin → Commercial → Contrato) is off.
  describe 'the payment step' do
    let(:stripe_client) { instance_double(Integrations::Stripe::Client) }

    before do
      Sales::ContractSettings.update!(enabled: false, auto_sign: true)
      quote.update!(billing_cycle: :annual)
      stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL)
        .to_return(status: 200, body: '<html><body><h1>Termos</h1><p>Conteúdo dos termos.</p></body></html>')
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe_client)
      allow(stripe_client).to receive(:create_customer).and_return(Struct.new(:id).new('cus_1'))
      allow(stripe_client).to receive(:update_customer)
      allow(stripe_client).to receive(:list_tax_ids).and_return(Struct.new(:data).new([]))
      allow(stripe_client).to receive(:create_tax_id)
      allow(stripe_client).to receive(:create_checkout_session).and_return(Struct.new(:id, :url).new('cs_1', 'https://checkout.stripe.com/x'))
      unlock
    end

    # The customer reads the terms on the page and signs that exact version; the
    # tests go through the same door.
    def sign_and_pay(method: 'pix', accept: '1', headers: {})
      # `trocar` keeps the form open on a sale already signed.
      get "/proposals/#{quote.public_token}/pagamento", params: { trocar: 1 }
      version_id = response.body[/name="terms_version_id" id="terms_version_id" value="(\d+)"/, 1] ||
                   response.body[/terms_version_id"[^>]*value="(\d+)"/, 1]

      post "/proposals/#{quote.public_token}/pagamento",
           params: { payment_method: method, accept_terms: accept, terms_version_id: version_id }.compact,
           headers: headers
    end

    it 'renders the terms on the page instead of only linking to them' do
      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Conteúdo dos termos')
      expect(response.body).to include('Role até o fim para liberar o aceite')
    end

    # The notice goes unread while it is quiet; somebody who tries to tick the
    # box before reading is told why nothing happened.
    it 'carries the warning it shows when the box is ticked too early' do
      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Role os termos até o fim para liberar o aceite.')
      expect(response.body).to include('text-red-600')
    end

    it 'shows the plan, the pix discount and the instalment cap' do
      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('10% de desconto')
      expect(response.body).to include('em 12x')
    end

    # The signature has to exist before the payment starts, and it has to say
    # where it came from.
    it 'records the signature with the address and the browser' do
      sign_and_pay(headers: { 'HTTP_USER_AGENT' => 'Mozilla/5.0 (Teste)' })

      acceptance = quote.reload.terms_acceptances.last
      expect(acceptance).to have_attributes(status: 'signed', signer_email: quote.prospect_email, user_agent: 'Mozilla/5.0 (Teste)')
      expect(acceptance.ip_address).to be_present
    end

    # A contract that changes after it was signed is not auditable.
    it 'freezes the terms as they read at the moment of signing' do
      sign_and_pay

      expect(quote.reload.terms_acceptances.last.terms_version.content).to include('Conteúdo dos termos')
    end

    it 'refuses to move on without the checkbox' do
      sign_and_pay(method: 'card', accept: nil)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('aceitar os termos')
      expect(quote.reload.terms_acceptances).to be_empty
    end

    # Coming back to the link is how a customer checks on the deal, and the link
    # is the same one from the first day to the last.
    it 'does not sign the terms a second time when the customer comes back' do
      sign_and_pay
      sign_and_pay

      expect(quote.reload.terms_acceptances.status_signed.count).to eq(1)
    end

    it 'signs again only when the wording changed' do
      sign_and_pay
      stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL)
        .to_return(status: 200, body: '<html><body><p>Outra redação dos termos.</p></body></html>')

      sign_and_pay

      expect(quote.reload.terms_acceptances.status_signed.count).to eq(2)
    end

    # Each plan is paid where it belongs: the monthly subscription on Stripe,
    # the long ones in instalments through AsaaS or by PIX.
    it 'offers pix and instalments on a long plan' do
      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('PIX')
      expect(response.body).to include('em 12x')
    end

    # "Total" on a monthly plan is the first invoice, setup fee included; what
    # comes back every month is only the subscription.
    it 'says what the first charge covers and what recurs' do
      quote.update!(billing_cycle: :monthly, subtotal_amount: 479_400, discount_amount: 0, total_amount: 479_400)
      create(:sales_quote_item, sales_quote: quote, name: 'Plataforma Auris', unit_amount: 89_700, recurring_interval: 'month')
      create(:sales_quote_item, sales_quote: quote, name: 'Implantação', unit_amount: 300_000, recurring_interval: nil)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Primeira cobrança de')
      expect(response.body).to include('R$ 897,00</strong> por mês')
      expect(response.body).to include('até você cancelar')
    end

    it 'offers only the card on a monthly plan' do
      quote.update!(billing_cycle: :monthly)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Cartão de crédito')
      expect(response.body).not_to include('em 12x')
      expect(response.body).not_to include('% de desconto')
    end

    def stub_asaas_installment(invoice_url:)
      asaas = instance_double(Integrations::Asaas::Client)
      allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
      allow(asaas).to receive(:find_customer).and_return(nil)
      allow(asaas).to receive(:create_customer).and_return({ 'id' => 'cus_1' })
      allow(asaas).to receive(:create_installment_payment)
        .and_return({ 'id' => 'pay_1', 'installment' => 'inst_1', 'invoiceUrl' => invoice_url })
      asaas
    end

    it 'sends a long plan paid by card to the AsaaS invoice URL' do
      stub_asaas_installment(invoice_url: 'https://www.asaas.com/i/1')

      sign_and_pay(method: 'card')

      expect(response).to redirect_to('https://www.asaas.com/i/1')
    end

    it 'offers boleto as a third option on a long plan' do
      quote.update!(boleto_enabled_at: Time.current)
      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Boleto')
    end

    it 'sends a long plan paid by boleto to the AsaaS boleto invoice URL' do
      quote.update!(boleto_enabled_at: Time.current)
      asaas = stub_asaas_installment(invoice_url: 'https://www.asaas.com/i/boleto_1')

      sign_and_pay(method: 'boleto')

      expect(response).to redirect_to('https://www.asaas.com/i/boleto_1')
      expect(asaas).to have_received(:create_installment_payment).with(hash_including(billing_type: 'BOLETO'))
    end

    # AsaaS brings the customer back to the payment page once the card is
    # approved.
    it 'asks AsaaS to come back to the payment page' do
      asaas = stub_asaas_installment(invoice_url: 'https://www.asaas.com/i/1')

      sign_and_pay(method: 'card')

      expect(asaas).to have_received(:create_installment_payment)
        .with(hash_including(success_url: a_string_ending_with("/proposals/#{quote.public_token}/pagamento?retorno=assinatura")))
    end

    # Every new AsaaS checkout cancels the open book and opens another.
    it 'goes back to the open AsaaS charge instead of opening another one' do
      asaas = stub_asaas_installment(invoice_url: 'https://www.asaas.com/i/1')
      sign_and_pay(method: 'card')

      post "/proposals/#{quote.public_token}/pagamento", params: { payment_method: 'card' }

      expect(response).to redirect_to('https://www.asaas.com/i/1')
      expect(asaas).to have_received(:create_installment_payment).once
    end

    it 'warns a boleto customer to come back for the token card' do
      quote.update!(boleto_enabled_at: Time.current)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('volte aqui para cadastrar o cartão dos tokens')
    end

    it 'offers the recurring card once the seller enabled it' do
      get "/proposals/#{quote.public_token}/pagamento"
      expect(response.body).not_to include('Cartão de crédito recorrente')

      quote.update!(card_recurring_enabled_at: Time.current)
      get "/proposals/#{quote.public_token}/pagamento"
      expect(response.body).to include('Cartão de crédito recorrente')
    end

    it 'does not offer boleto on a monthly plan' do
      quote.update!(billing_cycle: :monthly)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).not_to include('Boleto')
    end

    it 'sends a monthly plan paid by card to the Stripe checkout' do
      quote.update!(billing_cycle: :monthly)

      sign_and_pay(method: 'card')

      expect(response).to redirect_to('https://checkout.stripe.com/x')
    end

    it 'keeps a pix sale here, with what the customer needs to pay' do
      sign_and_pay

      follow_redirect!
      expect(response.body).to include('AURIS AI SERVIÇOS DE TECNOLOGIA LTDA')
      expect(response.body).to include(quote.prospect_phone)
    end

    # Signing has to point at the text the customer actually read; without the
    # version the page rendered, a wording changed in between would be the one
    # on file.
    it 'refuses a signature that does not name the version that was read' do
      post "/proposals/#{quote.public_token}/pagamento", params: { payment_method: 'pix', accept_terms: '1' }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('Recarregue a página')
      expect(quote.reload.terms_acceptances.status_signed).to be_empty
    end

    # The lead needs to see the cuts that survive the reservation window —
    # a scoped waiver like "Isenção da Implantação (100%)" is not part of
    # the meeting courtesy and still holds. Rendering only the Total would
    # look like the discount vanished.
    it 'keeps the non-meeting discount breakdown on the page after the reservation lapses' do
      quote.update!(
        reserved_until: 1.day.ago,
        subtotal_amount: 1_540_020,
        discount_amount: 270_000,
        total_amount: 1_270_020,
        meeting_discount: false,
        meeting_discount_amount: 0,
        discount_summary: 'cupom Isenção da Implantação (100%)'
      )

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('A reserva venceu')
      expect(response.body).to include('Desconto (cupom Isenção da Implantação (100%))')
      expect(response.body).to include('R$ 2.700,00')
      expect(response.body).to include('R$ 12.700,20')
    end

    # Signing against a page nobody could read would leave an empty contract on
    # file, so the flow stops instead.
    it 'stops when the terms page cannot be read' do
      stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL).to_return(status: 503)

      get "/proposals/#{quote.public_token}/pagamento"

      expect(response.body).to include('Termos indisponíveis')
      expect(response.body).not_to include('Role até o fim')
      expect(quote.reload.terms_acceptances.status_signed).to be_empty
    end
  end

  # Tokens and subscription on the same page, each settled on its own and in
  # any order.
  describe 'the tokens and the subscription side by side' do
    let(:stripe_client) { instance_double(Integrations::Stripe::Client) }

    before do
      quote.update!(stripe_customer_id: 'cus_1')
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe_client)
      allow(stripe_client).to receive(:create_setup_session).and_return(Struct.new(:id, :url).new('cs_setup', 'https://checkout.stripe.com/setup'))
      stub_request(:get, Sales::TermsFetcherService::DEFAULT_URL)
        .to_return(status: 200, body: '<html><body><p>Conteúdo dos termos.</p></body></html>')
      unlock
    end

    def checkout(params = {})
      get "/proposals/#{quote.public_token}/pagamento", params: params
      response.body
    end

    it 'shows both items open, tokens first, before anything is paid' do
      body = checkout

      expect(body.index('Forma de pagamento dos tokens')).to be < body.index('Pagamento da assinatura')
      expect(body).to include('Cadastrar cartão')
      expect(body).to include('Termos de uso')
      expect(body).to include('Nada é cobrado agora')
      expect(body).to include('cobrados todo mês conforme o uso')
      expect(body).to include('Conclua os dois itens acima. Depois disso, podemos iniciar a sua implantação.')
    end

    it 'shows the same page on the monthly plan once the details are confirmed' do
      quote.update!(billing_cycle: :monthly)

      expect(checkout).to include('Cadastrar cartão')
      expect(response.body).to include('também será usado nas')
    end

    it 'does not warn an annual customer that the token card carries the subscription' do
      quote.update!(billing_cycle: :annual)

      expect(checkout).not_to include('também será usado nas')
    end

    it 'lets the customer save the token card before paying, and come back to this page' do
      post "/proposals/#{quote.public_token}/tokens"

      expect(stripe_client).to have_received(:create_setup_session).with(
        hash_including(customer_id: 'cus_1',
                       urls: hash_including(success: a_string_ending_with("/proposals/#{quote.public_token}/pagamento?retorno=tokens")))
      )
      expect(response).to redirect_to('https://checkout.stripe.com/setup')
    end

    it 'points the token card back to what is still missing when the contract is not signed' do
      quote.update!(billing_cycle: :annual)
      allow(Sales::ContractSettings).to receive(:enabled?).and_return(true)

      post "/proposals/#{quote.public_token}/tokens"

      expect(stripe_client).not_to have_received(:create_setup_session)
      expect(response).to redirect_to(sales_proposal_terms_path(quote.public_token))
    end

    it 'does not open another Stripe session once the tokens are settled' do
      quote.update!(token_card_waived_at: Time.current)

      post "/proposals/#{quote.public_token}/tokens"

      expect(stripe_client).not_to have_received(:create_setup_session)
      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    # A PIX sale has no customer in Stripe until the payment is registered by
    # the finance team, and the card for the token charges is saved before
    # that — it has to hang off a customer we can bill later.
    it 'creates the stripe customer of a pix sale before saving the card' do
      quote.update!(status: :signed, payment_method: :pix, stripe_customer_id: nil)
      allow(stripe_client).to receive_messages(create_customer: Struct.new(:id).new('cus_pix'),
                                               list_tax_ids: Struct.new(:data).new([]))
      allow(stripe_client).to receive(:update_customer)
      allow(stripe_client).to receive(:create_tax_id)

      post "/proposals/#{quote.public_token}/tokens"

      expect(stripe_client).to have_received(:create_setup_session).with(hash_including(customer_id: 'cus_pix'))
      expect(quote.reload.stripe_customer_id).to eq('cus_pix')
    end

    it 'marks the token card done and points at the subscription still missing' do
      quote.update!(token_payment_method_id: 'seti_1')

      body = checkout

      expect(body).to include('Cartão cadastrado.')
      expect(body).not_to include('Cadastrar cartão')
      expect(body).to include('Falta só o pagamento da assinatura')
    end

    it 'shows the tokens by boleto as done when the team allowed it' do
      quote.update!(token_card_waived_at: Time.current)

      expect(checkout).to include('Tokens por boleto')
    end

    # Paid first: the page still opens, with the subscription marked as done.
    it 'keeps the page open for a paid sale still missing the token card' do
      quote.update!(status: :converted, payment_method: :pix)

      body = checkout

      expect(body).to include('Pagamento confirmado.')
      expect(body).to include('Cadastrar cartão')
      expect(body).to include('Falta só cadastrar a forma de pagamento dos tokens')
      expect(body).not_to include('Alterar forma de pagamento')
    end

    it 'says all is set once both are done' do
      quote.update!(status: :converted, token_payment_method_id: 'seti_1')

      expect(checkout).to include('Tudo certo! Vamos iniciar a sua implantação.')
    end

    it 'keeps the PIX to pay on the page while it is pending' do
      quote.update!(status: :signed, payment_method: :pix)

      body = checkout

      expect(body).to include('Aguardando pagamento')
      expect(body).to include('AURIS AI SERVIÇOS DE TECNOLOGIA LTDA')
      expect(body).to include('Alterar forma de pagamento')
      expect(body).to include('Cadastrar cartão')
    end

    # A customer who closed the AsaaS tab needs a way back to their barcode.
    it 'lets a boleto customer reopen the AsaaS invoice link' do
      quote.update!(status: :signed, payment_method: :boleto, asaas_invoice_url: 'https://www.asaas.com/i/boleto_1')

      body = checkout

      expect(body).to include('Abrir o boleto')
      expect(body).to include('https://www.asaas.com/i/boleto_1')
      expect(body).to include('volte aqui para cadastrar o cartão dos tokens')
    end

    it 'shows the payment options again when the customer asks to change' do
      quote.update!(status: :signed, payment_method: :pix)

      expect(checkout(trocar: 1)).to include('Forma de pagamento')
      expect(response.body).to include('Termos de uso')
    end

    # The return from Stripe or AsaaS only says the confirmation is on its
    # way: the webhook is what settles the payment.
    it 'waits for the webhook when the customer comes back from the payment' do
      quote.update!(status: :signed, payment_method: :card, asaas_invoice_url: 'https://www.asaas.com/i/1')

      body = checkout(retorno: 'assinatura')

      expect(body).to include('Estamos confirmando o seu pagamento')
      expect(body).to include('A confirmação pode levar alguns minutos')
      expect(quote.reload).to be_signed
    end

    it 'waits for the webhook when the customer comes back from saving the card' do
      body = checkout(retorno: 'tokens')

      expect(body).to include('Estamos confirmando o cadastro do seu cartão')
      expect(quote.reload.token_card_settled?).to be(false)
    end
  end

  # The old addresses stay valid: they point at the payment page while
  # anything is missing.
  describe 'the links already sent' do
    before { unlock }

    it 'sends the old tokens step to the payment page' do
      get "/proposals/#{quote.public_token}/tokens"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    it 'sends the old payment return to the payment page, waiting for the confirmation' do
      get "/proposals/#{quote.public_token}/obrigado"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token, retorno: 'assinatura'))
    end

    it 'sends the tracking page to the payment page while the token card is missing' do
      quote.update!(status: :converted, payment_method: :pix)

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end

    it 'sends the tracking page to the payment page while the subscription is unpaid' do
      quote.update!(status: :signed, payment_method: :pix, token_payment_method_id: 'seti_1')

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response).to redirect_to(sales_proposal_checkout_path(quote.public_token))
    end
  end

  describe 'the status page' do
    before { unlock }

    def current_step_pattern(label)
      /text-woot-600 font-medium">\s*\d+\.\s*#{Regexp.escape(label)}/
    end

    it 'says the access is being created once the payment landed' do
      quote.update!(status: :paid, token_payment_method_id: 'seti_1')

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response.body).to include('Estamos criando o seu acesso')
    end

    it 'tells the converted customer the onboarding is under way' do
      quote.update!(status: :converted, token_payment_method_id: 'seti_1')

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response.body).to include('time já está preparando a implantação')
      expect(response.body).to match(current_step_pattern('Onboarding'))
    end

    it 'says the tokens go by boleto when the team waived the card' do
      quote.update!(status: :converted, token_card_waived_at: Time.current)

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response.body).to include('sem cartão cadastrado')
    end

    # In narrow viewports the step labels didn't fit; the partial hides the
    # label of any non-current step behind a `hidden sm:inline` span.
    it 'collapses the non-current step names on mobile only' do
      quote.update!(status: :converted, token_payment_method_id: 'seti_1')

      get "/proposals/#{quote.public_token}/acompanhamento"

      expect(response.body).to include('<span class="hidden sm:inline">. Reservar</span>')
      expect(response.body).not_to include('<span class="hidden sm:inline">. Onboarding</span>')
      expect(response.body).not_to include('Tokens</span>')
      expect(response.body).to include('flex-none min-w-[26px] sm:flex-1 sm:min-w-0')
    end
  end
end
