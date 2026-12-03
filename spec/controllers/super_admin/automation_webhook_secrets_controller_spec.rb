require 'rails_helper'

RSpec.describe 'Super Admin automation webhook secret', type: :request do
  let(:super_admin) { create(:super_admin) }

  before { sign_in(super_admin, scope: :super_admin) }

  it 'shows the secret on Settings → Automations, generated on the first visit' do
    get '/super_admin/app_config?config=automations'

    expect(response).to have_http_status(:success)
    expect(response.body).to include(AutomationRules::WebhookSecret.value)
  end

  it 'rotates the secret' do
    old_secret = AutomationRules::WebhookSecret.value

    post '/super_admin/automation_webhook_secret'

    expect(response).to redirect_to('/super_admin/app_config?config=automations')
    expect(AutomationRules::WebhookSecret.value).not_to eq(old_secret)
  end
end
