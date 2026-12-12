require 'rails_helper'

RSpec.describe 'Super Admin Application Config API', type: :request do
  let(:super_admin) { create(:super_admin) }

  describe 'GET /super_admin/app_config' do
    context 'when it is an unauthenticated super admin' do
      it 'returns unauthorized' do
        get '/super_admin/app_config'
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an authenticated super admin' do
      let!(:config) { create(:installation_config, { name: 'FB_APP_ID', value: 'TESTVALUE' }) }

      it 'shows the app_config page' do
        sign_in(super_admin, scope: :super_admin)
        get '/super_admin/app_config?config=facebook'
        expect(response).to have_http_status(:success)
        expect(response.body).to include(config.value)
      end
    end
  end

  # The Auris-only sections live in their own mapping so a sync with upstream
  # does not conflict on every entry.
  describe 'the AsaaS section' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'shows the key of the account money comes in through' do
      create(:installation_config, name: 'ASAAS_API_KEY', value: '$aact_test_key')

      get '/super_admin/app_config?config=asaas'

      expect(response).to have_http_status(:success)
      expect(response.body).to include('$aact_test_key')
    end

    it 'saves the key' do
      post '/super_admin/app_config?config=asaas', params: { app_config: { ASAAS_API_KEY: '$aact_nova' } }

      expect(GlobalConfig.get('ASAAS_API_KEY')['ASAAS_API_KEY']).to eq('$aact_nova')
    end

    # A secret field renders as dots and browsers do not always echo the
    # current value back on paste / autofill. Submitting an empty secret
    # used to wipe the row — losing production credentials the moment an
    # admin opened the AsaaS tab and clicked Submit to save another
    # config on the same page.
    it 'keeps a stored secret when the input is submitted blank' do
      create(:installation_config, name: 'ASAAS_API_KEY', value: '$aact_prod_live')

      post '/super_admin/app_config?config=asaas', params: { app_config: { ASAAS_API_KEY: '' } }

      expect(GlobalConfig.get('ASAAS_API_KEY')['ASAAS_API_KEY']).to eq('$aact_prod_live')
    end

    # But rotating a secret is a normal admin gesture — a non-empty value
    # still overwrites the stored one, so the guard only fires when the
    # input actually arrives blank.
    it 'rotates a stored secret when a new value is submitted' do
      create(:installation_config, name: 'ASAAS_API_KEY', value: '$aact_prod_live')

      post '/super_admin/app_config?config=asaas', params: { app_config: { ASAAS_API_KEY: '$aact_prod_rotated' } }

      expect(GlobalConfig.get('ASAAS_API_KEY')['ASAAS_API_KEY']).to eq('$aact_prod_rotated')
    end

    # A non-secret config (integer/text) still accepts a blank to mean
    # "clear it" — the guard is scoped to `type: secret` alone, where the
    # risk/reward calculus is different.
    it 'clears a non-secret config when the input is submitted blank' do
      create(:installation_config, name: 'ASAAS_MAX_INSTALLMENTS', value: '12')

      post '/super_admin/app_config?config=asaas', params: { app_config: { ASAAS_MAX_INSTALLMENTS: '' } }

      expect(GlobalConfig.get('ASAAS_MAX_INSTALLMENTS')['ASAAS_MAX_INSTALLMENTS']).to be_blank
    end

    # Every section is an allowlist: a key that is not part of it must not be
    # writable through it.
    it 'refuses to write another section key through it' do
      post '/super_admin/app_config?config=asaas', params: { app_config: { STRIPE_SECRET_KEY: 'sk_live_x' } }

      expect(GlobalConfig.get('STRIPE_SECRET_KEY')['STRIPE_SECRET_KEY']).to be_blank
    end

    it 'is listed in the settings menu' do
      get '/super_admin/settings'

      expect(response.body).to include('AsaaS')
    end
  end

  # The proposal a prospect opens is neither the console nor the product, and
  # what it carries was living in the database with no screen to reach it.
  describe 'the Comercial section' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'holds the logo and the pix code of the proposal' do
      create(:installation_config, name: 'SALES_PIX_PAYLOAD', value: '00020101021126360014br.gov.bcb.pix')
      create(:installation_config, name: 'SALES_PROPOSAL_LOGO', value: '/brand-assets/auris_sales_logo.png')

      get '/super_admin/app_config?config=commercial'

      expect(response.body).to include('00020101021126360014br.gov.bcb.pix')
      expect(response.body).to include('/brand-assets/auris_sales_logo.png')
    end

    it 'saves the logo of the proposal' do
      post '/super_admin/app_config?config=commercial',
           params: { app_config: { SALES_PROPOSAL_LOGO: '/brand-assets/auris_sales_logo.png' } }

      expect(GlobalConfig.get('SALES_PROPOSAL_LOGO')['SALES_PROPOSAL_LOGO']).to eq('/brand-assets/auris_sales_logo.png')
    end

    it 'is listed in the settings menu' do
      get '/super_admin/settings'

      expect(response.body).to include('Comercial')
    end
  end

  describe 'POST /super_admin/app_config' do
    context 'when it is an unauthenticated super admin' do
      it 'returns unauthorized' do
        post '/super_admin/app_config', params: { app_config: { TESTKEY: 'TESTVALUE' } }
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an aunthenticated super admin' do
      it 'shows the app_config page' do
        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=facebook', params: { app_config: { FB_APP_ID: 'FB_APP_ID' } }

        expect(response).to have_http_status(:found)
        expect(response).to redirect_to(super_admin_settings_path)
        expect(flash[:notice]).to be_present
        expect(flash[:alert]).to be_blank
        expect(flash[:success]).to be_blank

        config = GlobalConfig.get('FB_APP_ID')
        expect(config['FB_APP_ID']).to eq('FB_APP_ID')
      end

      it 'asks admins to restart web and worker processes for runtime config changes' do
        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=captain', params: { app_config: { CAPTAIN_OPEN_AI_ENDPOINT: 'https://api.openai.com' } }

        expect(response).to have_http_status(:found)
        expect(response).to redirect_to(super_admin_settings_path)
        expect(flash[:success]).to be_present
        expect(flash[:alert]).to be_blank
        expect(flash[:notice]).to be_blank
      end
    end
  end

  # Settings → Commercial also holds where the proposal messages to leads go
  # out from on WhatsApp: an account, one of its inboxes, and the reminder time.
  describe 'the Commercial section' do
    let(:account) { create(:account, name: 'Auris Comercial') }
    let(:inbox) { create(:inbox, account: account, name: 'Vendedor principal') }

    before { sign_in(super_admin, scope: :super_admin) }

    it 'offers the accounts and their inboxes' do
      inbox
      get '/super_admin/app_config?config=commercial'

      expect(response).to have_http_status(:success)
      expect(response.body).to include("#{account.id} · Auris Comercial", "#{inbox.id} · Vendedor principal", "data-account-id=\"#{account.id}\"")
    end

    it 'saves the account, the inbox and the reminder time' do
      post '/super_admin/app_config?config=commercial', params: {
        app_config: { COMMERCIAL_WHATSAPP_ACCOUNT_ID: account.id, COMMERCIAL_WHATSAPP_INBOX_ID: inbox.id,
                      COMMERCIAL_RESERVATION_REMINDER_TIME: '12:30' }
      }

      GlobalConfig.clear_cache
      expect(Sales::LeadWhatsappMessenger.inbox_id).to eq(inbox.id)
      expect(Sales::LeadWhatsappMessenger.account_id).to eq(account.id)
    end

    it 'saves the billing WhatsApp apart from the commercial one, and allows leaving it blank' do
      billing_inbox = create(:inbox, account: account)
      params = { COMMERCIAL_WHATSAPP_ACCOUNT_ID: account.id, COMMERCIAL_WHATSAPP_INBOX_ID: inbox.id,
                 COMMERCIAL_RESERVATION_REMINDER_TIME: '12:30' }

      post '/super_admin/app_config?config=commercial',
           params: { app_config: params.merge(BILLING_WHATSAPP_ACCOUNT_ID: account.id, BILLING_WHATSAPP_INBOX_ID: billing_inbox.id) }
      GlobalConfig.clear_cache
      expect(Billing::OverdueNoticeService.whatsapp_inbox).to eq(billing_inbox)

      post '/super_admin/app_config?config=commercial',
           params: { app_config: params.merge(BILLING_WHATSAPP_ACCOUNT_ID: '', BILLING_WHATSAPP_INBOX_ID: '') }
      GlobalConfig.clear_cache
      expect(Billing::OverdueNoticeService.whatsapp_inbox).to be_nil
    end

    it 'refuses a billing inbox that belongs to another account' do
      post '/super_admin/app_config?config=commercial', params: {
        app_config: { COMMERCIAL_WHATSAPP_ACCOUNT_ID: account.id, COMMERCIAL_WHATSAPP_INBOX_ID: inbox.id,
                      COMMERCIAL_RESERVATION_REMINDER_TIME: '12:30', BILLING_WHATSAPP_ACCOUNT_ID: account.id,
                      BILLING_WHATSAPP_INBOX_ID: create(:inbox, account: create(:account)).id }
      }

      expect(flash[:alert]).to include('caixa de cobrança')
    end

    it 'refuses an inbox that belongs to another account' do
      other_inbox = create(:inbox, account: create(:account))

      post '/super_admin/app_config?config=commercial', params: {
        app_config: { COMMERCIAL_WHATSAPP_ACCOUNT_ID: account.id, COMMERCIAL_WHATSAPP_INBOX_ID: other_inbox.id,
                      COMMERCIAL_RESERVATION_REMINDER_TIME: '12:30' }
      }

      expect(flash[:alert]).to include('não pertence à conta')
      expect(InstallationConfig.find_by(name: 'COMMERCIAL_WHATSAPP_INBOX_ID')&.value).not_to eq(other_inbox.id.to_s)
    end
  end

  describe 'the Limites da API group on General' do
    before { sign_in(super_admin, scope: :super_admin) }

    after { ApiRateLimits.reset! }

    it 'shows the WhatsApp switch and the API limits in their own blocks' do
      get '/super_admin/app_config?config=general'

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Indicador de preço do WhatsApp', 'Limites da API', 'IPs internos', 'Limite por IP',
                                       'Limite por token', 'Envio de mensagens por caixa')
      expect(response.body).to include('id="app_config_WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED" value="true" class="peer sr-only"')
    end

    it 'turns the WhatsApp window indicator on and off with the switch' do
      post '/super_admin/app_config?config=general', params: { app_config: { WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED: 'true' } }
      expect(GlobalConfigService.load('WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED', 'false').to_s).to eq('true')

      post '/super_admin/app_config?config=general', params: { app_config: { WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED: 'false' } }
      expect(GlobalConfigService.load('WHATSAPP_MESSAGING_WINDOW_INDICATOR_ENABLED', 'false').to_s).to eq('false')
    end

    it 'saves the internal IPs and the limits, applied without a restart' do
      post '/super_admin/app_config?config=general', params: {
        app_config: { API_INTERNAL_IPS: "100.62.125.0/24\n2804:14c::/32", API_RATE_LIMIT_PER_IP: '900',
                      API_RATE_LIMIT_PER_TOKEN: '600', API_RATE_LIMIT_MESSAGES_PER_INBOX: '30' }
      }

      expect(response).to redirect_to(super_admin_settings_path)
      expect(ApiRateLimits.internal_ip?('100.62.125.8')).to be(true)
      expect(ApiRateLimits.messages_per_inbox).to eq(30)
    end

    it 'refuses a line that is not an IP or a range' do
      post '/super_admin/app_config?config=general', params: { app_config: { API_INTERNAL_IPS: "10.0.0.1\nservidor-n8n" } }

      expect(flash[:alert]).to include('servidor-n8n')
      expect(InstallationConfig.find_by(name: 'API_INTERNAL_IPS')&.value.to_s).not_to include('servidor-n8n')
    end
  end
end
