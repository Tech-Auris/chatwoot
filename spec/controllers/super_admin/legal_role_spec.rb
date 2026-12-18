require 'rails_helper'

RSpec.describe 'Super admin restricted to the legal records', type: :request do
  let(:legal_admin) { create(:super_admin, super_admin_role: SuperAdmin::LEGAL_ROLE) }

  before { sign_in(legal_admin, scope: :super_admin) }

  it 'reaches the terms acceptances audit' do
    get '/super_admin/terms_acceptances'

    expect(response).to have_http_status(:success)
    expect(response.body).to include('Terms of use')
    expect(response.body).not_to include('Financial', 'Commercial')
  end

  it 'is turned away from the rest of the console' do
    %w[/super_admin /super_admin/accounts /super_admin/financial/products /super_admin/commercial/quotes].each do |path|
      get path

      expect(response).to redirect_to('/super_admin/terms_acceptances')
    end
    expect(flash[:alert]).to include('aceites dos Termos')
  end
end
