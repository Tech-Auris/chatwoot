require 'rails_helper'

RSpec.describe 'Professional access API', type: :request do
  let(:account) { create(:account, erp_enabled: true, internal_onboarding_migrated: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:professional) { create(:professional, account: account, name: 'Dra. Ana') }
  let(:url) { "/api/v1/accounts/#{account.id}/professionals/#{professional.id}/access" }

  describe 'POST /professionals/:id/access' do
    it 'invites the professional as a professional login linked to the record' do
      post url, params: { email: 'Ana@Clinica.com' }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      user = professional.reload.user
      expect(user).to have_attributes(email: 'ana@clinica.com', name: 'Dra. Ana')
      expect(user).not_to be_confirmed
      expect(account.account_users.find_by(user: user)).to be_professional
      expect(response.parsed_body['payload']['access']).to eq('status' => 'invited', 'email' => 'ana@clinica.com',
                                                              'sees_all_medical_records' => false)
    end

    it 'refuses an e-mail that is already a member of the account' do
      agent = create(:user, account: account, role: :agent)

      post url, params: { email: agent.email }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(professional.reload.user).to be_nil
      expect(account.account_users.find_by(user: agent)).to be_agent
    end

    it 'is for administrators only' do
      manager = create(:user, account: account, role: :manager)

      post url, params: { email: 'ana@clinica.com' }, headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(professional.reload.user).to be_nil
    end

    it 'needs the Padrão plan' do
      account.update!(erp_enabled: false)

      post url, params: { email: 'ana@clinica.com' }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH /professionals/:id/access' do
    it "lets an administrator open every patient's medical record to the professional" do
      patch url, params: { sees_all_medical_records: true }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('payload', 'access', 'sees_all_medical_records')).to be(true)
      expect(professional.reload.sees_all_medical_records).to be(true)
    end

    it 'is not for managers' do
      manager = create(:user, account: account, role: :manager)

      patch url, params: { sees_all_medical_records: true }, headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(professional.reload.sees_all_medical_records).to be(false)
    end
  end

  describe 'DELETE /professionals/:id/access' do
    it 'removes the login and keeps the professional' do
      doctor = create(:user, account: account, role: :professional)
      professional.update!(user: doctor)

      delete url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(professional.reload).to have_attributes(user_id: nil, active: true)
      expect(account.account_users.find_by(user: doctor)).to be_nil

      get "/api/v1/accounts/#{account.id}/my_agenda", headers: doctor.create_new_auth_token
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it 'does not hand out the professional role through the agents API' do
    post "/api/v1/accounts/#{account.id}/agents", params: { email: 'x@clinica.com', name: 'X', role: 'professional' },
                                                  headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
