require 'rails_helper'

RSpec.describe 'Mandatory MFA', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, password: 'Test@123456') }
  let(:super_admin) { create(:super_admin, password: 'Test@123456') }

  before { allow(Chatwoot).to receive(:mfa_enabled?).and_return(true) }

  def sign_in_dashboard(user)
    post '/auth/sign_in', params: { email: user.email, password: 'Test@123456' }, as: :json
  end

  def sign_in_console(user)
    post '/super_admin/sign_in', params: { super_admin: { email: user.email, password: 'Test@123456' } }
  end

  describe 'dashboard sign in' do
    it 'works during the setup window and tells the deadline' do
      sign_in_dashboard(admin)

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['data']['mfa_setup_deadline']).to be_present
    end

    it 'is refused after the window' do
      admin.update!(mfa_required_since: 8.days.ago)

      sign_in_dashboard(admin)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['error_code']).to eq('mfa_setup_overdue')
    end

    it 'is refused through an SSO link too' do
      admin.update!(mfa_required_since: 8.days.ago)

      post '/auth/sign_in', params: { email: admin.email, sso_auth_token: admin.generate_sso_auth_token }, as: :json

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'super admin console' do
    it 'refuses the sign in after the window' do
      super_admin.update!(mfa_required_since: 8.days.ago)

      sign_in_console(super_admin)

      expect(response).to redirect_to('/super_admin/sign_in')
      expect(flash[:error]).to eq(I18n.t('errors.mfa.setup_overdue'))
    end

    it 'ends an open console session once the window is over' do
      sign_in(super_admin, scope: :super_admin)
      super_admin.update!(mfa_required_since: 8.days.ago)

      get '/super_admin/users'

      expect(response).to redirect_to('/super_admin/sign_in')
    end

    it 'warns about the deadline during the window' do
      sign_in(super_admin, scope: :super_admin)

      get '/super_admin/users'

      expect(response.body).to include('Two-factor authentication is mandatory')
    end

    it 'lets a super admin grant a new window' do
      admin.update!(mfa_required_since: 8.days.ago)
      sign_in(super_admin, scope: :super_admin)

      post "/super_admin/users/#{admin.id}/extend_mfa_grace"

      expect(Mfa::EnforcementService.new(user: admin.reload)).not_to be_overdue
    end
  end

  it 'does not let an administrator disable MFA' do
    admin.update!(otp_required_for_login: true)

    delete '/api/v1/profile/mfa', params: { password: 'Test@123456' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(admin.reload.otp_required_for_login).to be(true)
  end
end
