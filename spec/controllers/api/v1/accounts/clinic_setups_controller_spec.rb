require 'rails_helper'

RSpec.describe 'Clinic guided setup API', type: :request do
  let(:account) do
    create(:account, internal_onboarding_migrated: true, name: 'Clínica Renove', email_contact: 'contato@renove.com.br',
                     name_owner: 'Ana', phone_contact: '11988776655', limits: { 'clinic_units' => 2 })
  end
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_setup" }

  describe 'GET /clinic_setup' do
    it 'prefills the wizard with the clinic data, the plan and the active units in creation order' do
      second = create(:clinic_unit, account: account, name: 'B', created_at: 1.day.ago)
      first = create(:clinic_unit, account: account, name: 'C', created_at: 2.days.ago, street: 'Rua A', telemedicine: true)
      first.save_business_hours!([{ weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00', note: 'só exames' }])
      create(:clinic_unit, account: account, active: false)
      create(:clinic_insurer, clinic_unit: first, name: 'Unimed')
      create(:clinic_insurer, clinic_unit: second, name: 'Unimed')
      create(:clinic_procedure, clinic_unit: first)
      create(:professional, account: account)

      get url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      payload = response.parsed_body['payload']
      expect(payload['clinic']).to eq('name' => 'Clínica Renove', 'email' => 'contato@renove.com.br', 'responsible' => 'Ana',
                                      'whatsapp' => '11988776655')
      expect(payload).to include('plan' => { 'units' => 2, 'professionals' => 1 }, 'onboarding_completed_at' => nil)
      expect(payload['units'].pluck('id')).to eq([first.id, second.id])
      expect(payload['units'].first).to include('street' => 'Rua A', 'telemedicine' => true)
      expect(payload['units'].first['business_hours']).to eq([{ 'weekday' => 1, 'active' => true, 'opens_at' => '08:00',
                                                                'closes_at' => '18:00', 'note' => 'só exames' }])
      expect(payload['counts']).to eq('insurers' => 1, 'price_tables' => 0, 'procedures' => 1, 'professionals' => 1,
                                      'private_only' => false)
    end

    it 'lets a manager in and keeps agents out' do
      manager = create(:user, account: account, role: :manager)
      agent = create(:user, account: account, role: :agent)

      get url, headers: manager.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)

      get url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'is not found for an account still on the Dashboard' do
      account.update!(internal_onboarding_migrated: false)

      get url, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'PATCH /clinic_setup' do
    it 'saves the Clínica block on the account, keeping only the WhatsApp digits' do
      patch url, params: { name: 'Renove', email: 'oi@renove.com.br', responsible: 'Bia', whatsapp: '(11) 97777-6666' },
                 headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:no_content)
      expect(account.reload).to have_attributes(name: 'Renove', email_contact: 'oi@renove.com.br', name_owner: 'Bia',
                                                phone_contact: '11977776666')
    end

    it 'rejects an invalid or too long e-mail' do
      patch url, params: { name: 'Renove', email: 'oi@renove', responsible: 'Bia', whatsapp: '11977776666' },
                 headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      patch url, params: { name: 'Renove', email: "#{'a' * 90}@renove.com.br", responsible: 'Bia', whatsapp: '11977776666' },
                 headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.reload.email_contact).to eq('contato@renove.com.br')
    end
  end

  describe 'POST /clinic_setup/complete' do
    it 'stamps the completion once and shows it in the readiness' do
      post "#{url}/complete", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:no_content)
      stamp = account.reload.clinic_onboarding_completed_at
      expect(stamp).to be_present
      expect(account.clinic_onboarding_completed_by_id).to eq(admin.id)

      travel_to(1.day.from_now) { post "#{url}/complete", headers: admin.create_new_auth_token, as: :json }
      expect(account.reload.clinic_onboarding_completed_at).to eq(stamp)

      get "/api/v1/accounts/#{account.id}/clinic_readiness", headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']['onboarding_completed']).to be(true)
    end
  end
end
