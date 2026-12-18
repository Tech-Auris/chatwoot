require 'rails_helper'

RSpec.describe 'Super Admin accounts API', type: :request do
  include ActiveJob::TestHelper

  let!(:super_admin) { create(:super_admin) }
  let!(:account) { create(:account) }

  describe 'GET /super_admin/accounts' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get '/super_admin/accounts'
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an authenticated user' do
      it 'shows the list of accounts' do
        sign_in(super_admin, scope: :super_admin)
        get '/super_admin/accounts'
        expect(response).to have_http_status(:success)
        expect(response.body).to include('New account')
        expect(response.body).to include(account.name)
      end

      it 'renders the new account page, where the secretary waits for the account to exist' do
        sign_in(super_admin, scope: :super_admin)

        get '/super_admin/accounts/new'

        expect(response).to have_http_status(:success)
        expect(response.body).to include('Disponível depois de criar a conta')
      end

      it 'starts a new account with the funnel on and reports in Brasília time' do
        sign_in(super_admin, scope: :super_admin)

        get '/super_admin/accounts/new'

        page = Nokogiri::HTML(response.body)
        expect(page.at_css('input[type=checkbox][name="auris_settings[funnel_enabled]"]')['checked']).to eq('checked')
        expect(page.at_css('select[name="account[reporting_timezone]"] option[selected]')['value']).to eq('America/Sao_Paulo')
      end

      it 'shows the secretary section on the edit page' do
        sign_in(super_admin, scope: :super_admin)

        get "/super_admin/accounts/#{account.id}/edit"

        expect(response.body).to include('AccountSecretary', 'secretary')
      end

      it 'shows the secretary version and filters by it' do
        version = create(:secretary_version, name: 'v3.2')
        on_version = create(:account, name: 'Clinica Na Versao')
        create(:account_secretary, account: on_version, secretary_version: version)
        sign_in(super_admin, scope: :super_admin)

        get '/super_admin/accounts', params: { search: "secretaria:#{version.id}" }
        expect(response.body).to include('Clinica Na Versao', 'v3.2', 'Secretary Version')
        expect(response.body).not_to include('Secretary Version Name')
        expect(response.body).not_to include(account.name)

        get '/super_admin/accounts', params: { search: 'secretaria:nenhuma' }
        expect(response.body).to include(account.name)
        expect(response.body).not_to include('Clinica Na Versao')
      end

      it 'shows the provider and LLM instead of the average ticket' do
        model = create(:ai_model, ai_provider: create(:ai_provider, name: 'OpenAI'), name: 'gpt-5.1')
        create(:account_secretary, account: account, ai_model: model)
        sign_in(super_admin, scope: :super_admin)

        get '/super_admin/accounts'
        expect(response.body).to include('Model AI', 'OpenAI - gpt-5.1')
        expect(response.body).not_to include('Average Ticket')
      end

      it 'filters by provider and LLM' do
        openai = create(:ai_provider, name: 'OpenAI')
        anthropic = create(:ai_provider, name: 'Anthropic')
        gpt = create(:ai_model, ai_provider: openai, name: 'gpt-5.1')
        claude = create(:ai_model, ai_provider: anthropic, name: 'Claude Sonnet 4.5')
        on_gpt = create(:account, name: 'Clinica No GPT')
        on_claude = create(:account, name: 'Clinica No Claude')
        create(:account_secretary, account: on_gpt, ai_model: gpt)
        create(:account_secretary, account: on_claude, ai_model: claude)
        sign_in(super_admin, scope: :super_admin)

        get '/super_admin/accounts', params: { search: "provedor:#{openai.id}" }
        expect(response.body).to include('Clinica No GPT')
        expect(response.body).not_to include('Clinica No Claude')

        get '/super_admin/accounts', params: { search: "provedor:#{anthropic.id} llm:#{claude.id}" }
        expect(response.body).to include('Clinica No Claude')
        expect(response.body).not_to include('Clinica No GPT')

        get '/super_admin/accounts', params: { search: 'llm:nenhum' }
        expect(response.body).to include(account.name)
        expect(response.body).not_to include('Clinica No GPT', 'Clinica No Claude')
      end

      # Real prod incident: typing any text in the Super Admin accounts
      # search box returned 500 ("column accounts.reporting_timezone does
      # not exist"). `reporting_timezone` is a `store_accessor` on the
      # jsonb `settings` column, not a real DB column — Administrate was
      # trying to auto-search it because `Field::Select` is searchable
      # by default. The dashboard entry now sets `searchable: false`.
      it 'returns a successful response when a search term is provided' do
        sign_in(super_admin, scope: :super_admin)
        get '/super_admin/accounts', params: { search: 'harmonize' }
        expect(response).to have_http_status(:success)
      end
    end
  end

  describe 'New account form defaults' do
    let(:contacts) { { name_owner: 'Dra. Ana', phone_contact: '+5511988887777', email_contact: 'ana@clinica.com.br' } }

    before { sign_in(super_admin, scope: :super_admin) }

    # What a browser posts back from the "New account" form: every field as rendered.
    def form_body(html)
      form = Nokogiri::HTML(html).at_css('form.form')
      inputs = form.css('input[name]:not([type=checkbox]):not([type=submit]), input[type=checkbox][checked]')
      inputs.map { |input| [input['name'], input['value'].to_s] } +
        form.css('textarea[name]').map { |textarea| [textarea['name'], textarea.text.delete_prefix("\n")] } +
        form.css('select[name]').map { |select| [select['name'], (select.at_css('option[selected]') || select.at_css('option'))&.[]('value').to_s] }
    end

    def post_form(fields, overrides = {})
      fields = fields.reject { |name, _| overrides.key?(name) } + overrides.to_a
      post '/super_admin/accounts', params: URI.encode_www_form(fields),
                                    headers: { 'CONTENT_TYPE' => 'application/x-www-form-urlencoded' }
    end

    def contact_params
      contacts.transform_keys { |key| "account[#{key}]" }
    end

    it 'opens with a new integration GUID each time, the default escalation message and the contacts marked required' do
      get '/super_admin/accounts/new'
      page = Nokogiri::HTML(response.body)
      first_guid = page.at_css('input[name="account[guid]"]')['value']
      get '/super_admin/accounts/new'
      second_guid = Nokogiri::HTML(response.body).at_css('input[name="account[guid]"]')['value']

      expect(first_guid).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      expect(second_guid).not_to eq(first_guid)
      expect(page.at_css('textarea[name="ai_config[mensagem_de_escala_para_o_usuario]"]').text.strip).to eq(Account::DEFAULT_ESCALATION_MESSAGE)
      expect(page.at_css('textarea[name="follow_up[end_flow][escalation_message]"]').text.strip).to be_empty
      %w[name_owner phone_contact email_contact].each do |attribute|
        expect(page.at_css("input[name=\"account[#{attribute}]\"]").ancestors('.field-unit').first['class']).to include('field-unit--required')
      end
    end

    it 'creates the account with the values shown when nothing is changed' do
      get '/super_admin/accounts/new'
      guid = Nokogiri::HTML(response.body).at_css('input[name="account[guid]"]')['value']

      expect { post_form(form_body(response.body), contact_params.merge('account[name]' => 'Clínica Nova')) }.to change(Account, :count).by(1)

      account = Account.order(:id).last
      expect(account).to have_attributes(name: 'Clínica Nova', guid: guid, funnel_enabled: true, ai_status_uses_attribute: true,
                                         reporting_timezone: 'America/Sao_Paulo', **contacts)
      expect(account.ai_config['mensagem_de_escala_para_o_usuario']).to eq(Account::DEFAULT_ESCALATION_MESSAGE)
      expect(account.allow_dynamic_special_scenario).to be(true)
      expect(account.follow_up).to eq(Account::DEFAULT_FOLLOW_UP)
    end

    it 'keeps a cleared message and an unticked default, and gives a cleared GUID a new one' do
      get '/super_admin/accounts/new'
      fields = form_body(response.body).reject { |name, value| name == 'auris_settings[funnel_enabled]' && value == '1' }

      post_form(fields, contact_params.merge('account[name]' => 'Clínica Nova', 'account[guid]' => '',
                                             'ai_config[mensagem_de_escala_para_o_usuario]' => ''))

      account = Account.order(:id).last
      expect(account.funnel_enabled).to be(false)
      expect(account.guid).to be_present
      expect(account.ai_config).to be_nil
    end

    it 'does not create the account without the owner and contacts, keeping what was typed' do
      get '/super_admin/accounts/new'
      fields = form_body(response.body)

      %w[name_owner phone_contact email_contact].each do |missing|
        expect do
          post_form(fields, contact_params.merge('account[name]' => 'Clínica Nova', "account[#{missing}]" => ''))
        end.not_to change(Account, :count)

        expect(response).to have_http_status(:unprocessable_content)
        page = Nokogiri::HTML(response.body)
        expect(page.at_css('#error_explanation').text).to include("can't be blank")
        expect(page.at_css('input[name="account[name]"]')['value']).to eq('Clínica Nova')
      end
    end

    it 'shows a repeated GUID as a form error' do
      account.update!(guid: 'guid-em-uso')
      get '/super_admin/accounts/new'

      post_form(form_body(response.body), contact_params.merge('account[name]' => 'Clínica Nova', 'account[guid]' => 'guid-em-uso'))

      expect(response).to have_http_status(:unprocessable_content)
      expect(Nokogiri::HTML(response.body).at_css('#error_explanation').text).to include('Guid has already been taken')
    end

    it 'still saves an older account without owner and contacts' do
      account.update_columns(name_owner: nil, phone_contact: nil, email_contact: nil) # rubocop:disable Rails/SkipsModelValidations

      put "/super_admin/accounts/#{account.id}", params: { account: { name: 'Renomeada' } }

      expect(account.reload.name).to eq('Renomeada')
    end
  end

  describe 'POST /super_admin/accounts/{account_id}/reset_cache' do
    before do
      create(:label, account: account)
      create(:inbox, account: account)
      create(:team, account: account)
    end

    after do
      Conversations::UnreadCounts::Store.clear_account!(account.id)
    end

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/super_admin/accounts/#{account.id}/reset_cache"
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an authenticated user' do
      it 'shows the list of accounts' do
        expect(account.cache_keys.keys).to contain_exactly(:inbox, :label, :team)
        sign_in(super_admin, scope: :super_admin)

        now_timestamp = (Time.now.utc.to_f * 1000).to_i
        post "/super_admin/accounts/#{account.id}/reset_cache"
        expect(response).to have_http_status(:redirect)
        expect(flash[:notice]).to eq('Cache keys cleared')

        range = now_timestamp..(now_timestamp + 10_000)
        expect(account.reload.cache_keys.values.all? { |v| range.cover?(v.to_i) }).to be(true)
      end
    end
  end

  describe 'POST /super_admin/accounts/{account_id}/dashboard_migration' do
    it 'starts a dry-run by default and an apply when asked' do
      sign_in(super_admin, scope: :super_admin)

      expect do
        post "/super_admin/accounts/#{account.id}/dashboard_migration"
        post "/super_admin/accounts/#{account.id}/dashboard_migration", params: { apply: 'true' }
      end.to have_enqueued_job(DashboardMigration::RunJob).twice

      expect(account.dashboard_migration_runs.order(:id).pluck(:apply, :super_admin_id)).to eq([[false, super_admin.id], [true, super_admin.id]])
      expect(response).to have_http_status(:redirect)
    end

    it 'shows the runs on the account page' do
      account.dashboard_migration_runs.create!(status: 'done', report: { 'counts' => { 'Unidade' => { 'criados' => 2 } }, 'review' => ['Cheque'] })
      sign_in(super_admin, scope: :super_admin)

      with_modified_env DASHBOARD_DB_URL: 'postgres://readonly@dashboard/db' do
        get "/super_admin/accounts/#{account.id}"
      end

      expect(response.body).to include('Simulate / compare (dry-run)', 'Unidade: 2 criados', '2 to create or change', 'Cheque')
    end
  end

  describe 'POST /super_admin/accounts/{account_id}/provision_simulator_inbox' do
    # Prod accounts don't auto-provision a Simulador inbox (that's env_test's
    # after_commit). Super Admin gets a manual button for QA / demos.
    let!(:prod_account) { create(:account, environment: :production) }

    before { sign_in(super_admin, scope: :super_admin) }

    it 'creates a Simulador channel + inbox and stamps simulator_inbox_id when the account has none' do
      expect(prod_account.simulator_inbox_id).to be_nil

      expect do
        post "/super_admin/accounts/#{prod_account.id}/provision_simulator_inbox"
      end.to change(Channel::Simulator, :count).by(1)

      prod_account.reload
      expect(prod_account.simulator_inbox_id).to be_present
      expect(Inbox.find(prod_account.simulator_inbox_id).name).to eq('Simulador')
      expect(flash[:notice]).to eq('Simulador inbox provisioned.')
    end

    it 'is a no-op when the account already has a live Simulador inbox' do
      existing_channel = Channel::Simulator.create!(account: prod_account)
      existing_inbox = prod_account.inboxes.create!(name: 'Simulador', channel: existing_channel)
      prod_account.update!(simulator_inbox_id: existing_inbox.id)

      expect do
        post "/super_admin/accounts/#{prod_account.id}/provision_simulator_inbox"
      end.not_to change(Channel::Simulator, :count)

      expect(prod_account.reload.simulator_inbox_id).to eq(existing_inbox.id)
      expect(flash[:notice]).to eq('Simulador inbox already exists — no action taken.')
    end

    it 'reprovisions when the cached simulator_inbox_id is stale (inbox deleted)' do
      prod_account.update!(simulator_inbox_id: 999_999_999)

      expect do
        post "/super_admin/accounts/#{prod_account.id}/provision_simulator_inbox"
      end.to change(Channel::Simulator, :count).by(1)

      expect(prod_account.reload.simulator_inbox_id).not_to eq(999_999_999)
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (Secretária section)' do
    let!(:reception) { create(:inbox, account: account) }
    let!(:sales) { create(:inbox, account: account) }
    let(:version) { create(:secretary_version) }
    let(:testing) { create(:secretary_version, status: :testing) }
    let(:ai_model) { create(:ai_model) }

    before { sign_in(super_admin, scope: :super_admin) }

    it 'saves the secretary with the account, in the same submit' do
      put "/super_admin/accounts/#{account.id}", params: {
        account: { name: 'Clinica Nova' },
        secretary: { secretary_version_id: version.id, simulator_version_id: testing.id, ai_model_id: ai_model.id, inbox_ids: ['', reception.id] }
      }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.name).to eq('Clinica Nova')
      expect(account.account_secretary).to have_attributes(secretary_version: version, simulator_version: testing, ai_model: ai_model)
      expect(reception.reload.secretary_enabled).to be(true)
      expect(sales.reload.secretary_enabled).to be(false)
    end

    it 'turns every inbox off when the list is cleared' do
      reception.update!(secretary_enabled: true)

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, secretary: { secretary_version_id: version.id, ai_model_id: ai_model.id, inbox_ids: [''] } }

      expect(reception.reload.secretary_enabled).to be(false)
    end

    it 'leaves the secretary untouched when the section was not posted' do
      reception.update!(secretary_enabled: true)

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name } }

      expect(reception.reload.secretary_enabled).to be(true)
    end

    it 'refuses a secretary without an LLM' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, secretary: { secretary_version_id: version.id, inbox_ids: [''] } }

      expect(flash[:alert]).to be_present
      expect(account.reload.account_secretary&.secretary_version).to be_nil
    end

    it 'refuses a testing version for the account' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, secretary: { secretary_version_id: testing.id, inbox_ids: [''] } }

      expect(flash[:alert]).to be_present
      expect(account.reload.account_secretary&.secretary_version).to be_nil
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (Auris menus section)' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'releases the Clínica virtual for the account' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, auris_menus: { virtual_clinic_enabled: '1' } }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.virtual_clinic_enabled).to be(true)
    end

    it 'releases the Prontuário menu for the account' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, auris_menus: { management_menu_enabled: '1' } }

      expect(account.reload.management_menu_enabled).to be(true)
    end

    it 'turns the WhatsApp voice calls feature on and off' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, auris_menus: { feature_channel_voice: '1' } }

      expect(account.reload.feature_enabled?('channel_voice')).to be(true)

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, auris_menus: { feature_channel_voice: '0' } }

      expect(account.reload.feature_enabled?('channel_voice')).to be(false)
    end

    it 'shows the voice calls checkbox on the edit page' do
      account.enable_features!('channel_voice')

      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to include('Ligações de voz (WhatsApp)', 'Prontuário')
      expect(response.body).to match(/checked="checked" name="auris_menus\[feature_channel_voice\]"/)
    end

    it 'hides the unassigned and all tabs from agents' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, auris_menus: { hide_agent_unassigned_tab: '1', hide_agent_all_tab: '0' } }

      expect(account.reload.hide_agent_unassigned_tab).to be(true)
      expect(account.hide_agent_all_tab).to be(true)
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (Auris settings section)' do
    let(:params) do
      {
        account: { name: account.name },
        auris_settings: {
          funnel_enabled: '1',
          ai_status_uses_attribute: '1',
          multi_language_ai: '1',
          whatsapp_groups_enabled: '1'
        }
      }
    end

    before { sign_in(super_admin, scope: :super_admin) }

    it 'persists Funnel and AI status toggles to their dedicated columns' do
      account.update!(funnel_enabled: false, ai_status_uses_attribute: false)

      put "/super_admin/accounts/#{account.id}", params: params

      expect(response).to have_http_status(:redirect)
      account.reload
      expect(account.funnel_enabled).to be(true)
      expect(account.ai_status_uses_attribute).to be(true)
    end

    it 'turns the Dashboard migration and the Padrão plan on separately, sending both to n8n' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { internal_onboarding_migrated: '1', erp_enabled: '0' })

      account.reload
      expect(account.internal_onboarding_migrated).to be(true)
      expect(account.erp_enabled).to be(false)
      expect(account.webhook_data[:settings]).to include(internal_onboarding_migrated: true, erp_enabled: false)
    end

    it 'stores the dynamic special scenarios flag in the account settings' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { allow_dynamic_special_scenario: '1' })

      expect(account.reload.settings['allow_dynamic_special_scenario']).to be(true)
      expect(account.webhook_data.dig(:settings, :allow_dynamic_special_scenario)).to be(true)
    end

    it 'turns the dynamic special scenarios flag off when unchecked' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { allow_dynamic_special_scenario: '0' })

      expect(account.reload.settings['allow_dynamic_special_scenario']).to be(false)
    end

    it 'opens the new account form with the dynamic special scenarios flag checked and the default follow-up' do
      get '/super_admin/accounts/new'

      expect(response).to have_http_status(:success)
      page = Nokogiri::HTML(response.body)
      expect(page.at_css('input[type=checkbox][name="auris_settings[allow_dynamic_special_scenario]"]')['checked']).to be_present
      expect(page.css('input[name="follow_up[steps][]"]').map { |input| input['value'] }).to eq(['240', '480', '720', nil, nil])
      expect(page.at_css('input[name="follow_up[end_flow][wait_minutes]"]')['value']).to eq('1440')
      expect(page.at_css('textarea[name="follow_up[end_flow][summary_message]"]').text.strip).to eq('@resumo@')
    end

    it 'turns the reopen handoff to the AI on and off' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { reopen_hands_to_ai: '1' })
      expect(account.reload.reopen_hands_to_ai).to be(true)

      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { reopen_hands_to_ai: '0' })
      expect(account.reload.reopen_hands_to_ai).to be(false)
    end

    it 'turns the flow builder on, bringing the delayed automations its waits need' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { flow_builder: '1' })
      expect(account.reload).to be_feature_enabled('flow_builder')
      expect(account).to be_feature_enabled('delayed_automations')
    end

    it 'turns delayed automations on and off as an account feature flag' do
      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { delayed_automations: '1' })
      expect(account.reload).to be_feature_enabled('delayed_automations')

      put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { delayed_automations: '0' })
      expect(account.reload).not_to be_feature_enabled('delayed_automations')
    end

    it 'flips the multi_language_ai column' do
      expect(account.multi_language_ai).to be(false)

      put "/super_admin/accounts/#{account.id}", params: params

      expect(response).to have_http_status(:redirect)
      expect(account.reload.multi_language_ai).to be(true)
    end

    it 'turns settings back off when the checkboxes are submitted unchecked' do
      account.update!(funnel_enabled: true, ai_status_uses_attribute: true, multi_language_ai: true)

      put "/super_admin/accounts/#{account.id}",
          params: params.merge(auris_settings: {
                                 funnel_enabled: '0',
                                 ai_status_uses_attribute: '0',
                                 multi_language_ai: '0',
                                 whatsapp_groups_enabled: '0'
                               })

      account.reload
      expect(account.funnel_enabled).to be(false)
      expect(account.ai_status_uses_attribute).to be(false)
      expect(account.multi_language_ai).to be(false)
      expect(account.whatsapp_groups_enabled).to be(false)
    end

    it 'turns WhatsApp groups off and re-sends the setup of the open QR Code connections' do
      channel = create(:channel_whatsapp, account: account, provider: 'baileys', validate_provider_config: false,
                                          sync_templates: false, provider_connection: { 'connection' => 'open' })

      expect do
        put "/super_admin/accounts/#{account.id}", params: params.deep_merge(auris_settings: { whatsapp_groups_enabled: '0' })
      end.to have_enqueued_job(Channels::Whatsapp::BaileysConnectionCheckJob).with(channel)

      expect(account.reload.whatsapp_groups_enabled).to be(false)
    end
  end

  describe 'Prontuário Auris (Padrão plan) in Super Admin' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'warns about duplicate CPFs next to the toggle, without blocking it' do
      create_list(:patient, 2, account: account, cpf: '529.982.247-25')
      create(:patient, account: account, cpf: '111.444.777-35')
      create(:patient, account: account, cpf: '')
      create(:patient, account: account, cpf: '')

      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to include('1 CPFs duplicados', '52998224725 · 2 pacientes')
      expect(response.body).not_to include('11144477735')

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, auris_settings: { erp_enabled: '1' } }
      expect(account.reload.erp_enabled).to be(true)
    end

    it 'lists the latest interest clicks of the account' do
      user = create(:user, account: account, name: 'Ana Recepção')
      PlanUpgradeEvent.create!(account: account, user: user, kind: :contract_click, screen: 'financial')

      get "/super_admin/accounts/#{account.id}"

      expect(response.body).to include('Interesse no Prontuário Auris', 'Ana Recepção', 'Contratar', 'Financeiro')
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (Clinic plan limits section)' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'shows the limits on the edit page' do
      account.update!(limits: { 'clinic_units' => 3 })

      get "/super_admin/accounts/#{account.id}/edit"

      page = Nokogiri::HTML(response.body)
      expect(page.at_css('input[name="clinic_plan_limits[clinic_units]"]')['value']).to eq('3')
      expect(page.at_css('input[name="clinic_plan_limits[professionals]"]')['value']).to be_nil
    end

    it 'saves the units and professionals limits, keeping the other limits, and drops a blank one' do
      account.update!(limits: { 'inboxes' => 2, 'professionals' => 4 })

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, clinic_plan_limits: { clinic_units: '3', professionals: '' } }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.limits).to eq('inboxes' => 2, 'clinic_units' => 3)
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (reporting_timezone)' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'persists the reporting_timezone selection from the form' do
      expect(account.reporting_timezone).to be_nil

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, reporting_timezone: 'America/Mexico_City' } }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.reporting_timezone).to eq('America/Mexico_City')
    end

    it 'clears the override when the blank option is submitted' do
      account.update!(reporting_timezone: 'America/Mexico_City')

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, reporting_timezone: '' } }

      expect(account.reload.reporting_timezone).to be_blank
    end

    it 'rejects an invalid timezone string' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, reporting_timezone: 'Mars/Olympus_Mons' } }

      # Administrate re-renders the edit form with 422 on validation failure.
      expect(response).to have_http_status(:unprocessable_content)
      expect(account.reload.reporting_timezone).to be_blank
    end

    it 'renders the timezone select on the edit form' do
      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to include('account[reporting_timezone]')
      expect(response.body).to include('America/Mexico_City')
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (AI setup section)' do
    let(:blank_ai_config) { Account::AI_CONFIG_FIELDS.keys.index_with { '' } }

    before { sign_in(super_admin, scope: :super_admin) }

    it 'saves the AI setup with its types, blank inputs as nil' do
      ai_config = blank_ai_config.merge('prompt_identity' => 'Você é Lia', 'bounce_seconds' => '0', 'flag_audio_on_off' => 'false',
                                        'time_padrao_de_escala' => '29')
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, ai_config: ai_config }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.ai_config).to eq(
        'prompt_identity' => 'Você é Lia', 'bounce_seconds' => 0, 'flag_audio_on_off' => false,
        'chatwoot_id_conversa_alerta' => nil, 'mensagem_de_escala_para_o_usuario' => nil, 'time_padrao_de_escala' => 29,
        'calendar_instructions' => nil, 'mensagens_fixas' => nil
      )
    end

    it 'never stores the audio flag as nil, defaulting it to true' do
      account.update!(ai_config: { prompt_identity: 'Você é Lia', flag_audio_on_off: false })

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, ai_config: blank_ai_config }

      expect(account.reload.ai_config['flag_audio_on_off']).to be(true)
    end

    it 'keeps an account without the AI setup without it when only the audio flag is at its default' do
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name },
                                                           ai_config: blank_ai_config.merge('flag_audio_on_off' => 'true') }

      expect(account.reload.ai_config).to be_nil
    end

    it 'saves the fixed messages as a list, dropping blank inputs' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name },
                    ai_config: blank_ai_config.merge('mensagens_fixas' => ['Vim pelo anúncio', '', "Oi!\nQuero o cupom"]) }

      expect(account.reload.ai_config['mensagens_fixas']).to eq(['Vim pelo anúncio', "Oi!\nQuero o cupom"])
    end

    it 'keeps an account without the AI setup without it when the fixed messages are blank too' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, ai_config: blank_ai_config.merge('mensagens_fixas' => ['', '']) }

      expect(account.reload.ai_config).to be_nil
    end

    it 'selects Sim on the audio flag of an account without the AI setup' do
      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to match(%r{<option selected="selected" value="true">Sim</option>})
      expect(response.body).not_to include('(vazio)')
    end

    it 'saves who answers for the clinic' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, name_owner: 'Dra. Ana', phone_contact: '+5511988887777', email_contact: 'ana@clinica.com' } }

      expect(account.reload).to have_attributes(name_owner: 'Dra. Ana', phone_contact: '+5511988887777', email_contact: 'ana@clinica.com')
    end

    it 'saves the integration guid, a blank one as nil, and refuses a guid of another account' do
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name, guid: ' b3f1c2d4-guid ' } }
      expect(account.reload.guid).to eq('b3f1c2d4-guid')

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name, guid: '' } }
      expect(account.reload.guid).to be_nil

      create(:account, guid: 'taken-guid')
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name, guid: 'taken-guid' } }
      expect(account.reload.guid).to be_nil
    end

    it 'renders the AI setup on the edit and show pages' do
      account.update!(ai_config: { prompt_identity: 'Você é Lia', flag_audio_on_off: false })

      get "/super_admin/accounts/#{account.id}/edit"
      expect(response.body).to include('ai_config[mensagem_de_escala_para_o_usuario]', 'Você é Lia')

      get "/super_admin/accounts/#{account.id}"
      expect(response.body).to include('AI setup', 'time_padrao_de_escala', 'Você é Lia')
    end

    it 'keeps an account without the AI setup without it when every input is blank' do
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, ai_config: blank_ai_config }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.ai_config).to be_nil
    end

    it 'clears the values of an account that has the AI setup' do
      account.update!(ai_config: { prompt_identity: 'Você é Lia' })

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, ai_config: blank_ai_config }

      expect(account.reload.ai_config).to eq(Account::AI_CONFIG_FIELDS.keys.index_with { nil }.merge('flag_audio_on_off' => true))
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (Follow-up section)' do
    let(:follow_up_params) do
      { steps: ['240', '480', '', '4320', ''],
        end_flow: { enabled: '1', wait_minutes: '60', summary_message: 'Resumo: @resumo@', escalation_message: '' } }
    end

    before { sign_in(super_admin, scope: :super_admin) }

    it 'saves the follow-up times and the closing setup, dropping blank inputs' do
      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name }, follow_up: follow_up_params }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.follow_up).to eq(
        'steps' => [240, 480, 4320],
        'end_flow' => { 'enabled' => true, 'wait_minutes' => 60, 'summary_message' => 'Resumo: @resumo@', 'escalation_message' => nil }
      )
    end

    it 'refuses more than five follow-ups' do
      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name }, follow_up: follow_up_params.merge(steps: %w[1 2 3 4 5 6]) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(account.reload.follow_up).to eq(Account::DEFAULT_FOLLOW_UP)
    end

    it 'leaves the follow-up untouched when the section was not posted' do
      account.update!(follow_up: { steps: [60] })

      put "/super_admin/accounts/#{account.id}", params: { account: { name: account.name } }

      expect(account.reload.follow_up).to eq('steps' => [60])
    end

    it 'renders the follow-up inputs on the edit form' do
      account.update!(follow_up: { steps: [240] })

      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to include('follow_up[steps][]')
      expect(response.body).to include('value="240"')
    end
  end

  describe 'DELETE /super_admin/accounts/{account_id}' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        delete "/super_admin/accounts/#{account.id}"
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an authenticated user' do
      it 'Deletes the account' do
        total_accounts = Account.count
        sign_in(super_admin, scope: :super_admin)

        perform_enqueued_jobs(only: DeleteObjectJob) do
          delete "/super_admin/accounts/#{account.id}"
        end

        expect(Account.count).to eq(total_accounts - 1)
      end
    end
  end

  describe 'PUT /super_admin/accounts/{account_id} (environment toggle)' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'flips the environment to production when submitted' do
      account.update!(environment: :test)

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, environment: 'production' } }

      expect(response).to have_http_status(:redirect)
      expect(account.reload.environment).to eq('production')
    end

    it 'flips the environment to test when submitted' do
      account.update!(environment: :production)

      put "/super_admin/accounts/#{account.id}",
          params: { account: { name: account.name, environment: 'test' } }

      expect(account.reload.environment).to eq('test')
    end

    it 'renders the EnvironmentField dropdown with the confirmation script on edit' do
      get "/super_admin/accounts/#{account.id}/edit"

      expect(response.body).to include('data-environment-select="true"')
      expect(response.body).to include('AMBIENTE DE TESTE')
    end
  end
end
