require 'rails_helper'

RSpec.describe Billing::Recipients do
  let(:account) { create(:account, email_contact: 'Contato@Clinica.com.br') }
  let(:auris_admin) { create(:user, email: 'time@auris.com.br') }

  before do
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('COMMERCIAL_ACCOUNT_ADMIN_USER_ID', '1').and_return(auris_admin.id.to_s)
    create(:account_user, account: account, user: auris_admin, role: :administrator)
    create(:account_user, account: account, user: create(:user, email: 'dono@clinica.com.br'), role: :manager)
    create(:account_user, account: account, user: create(:user, email: 'admin@clinica.com.br'), role: :administrator)
    create(:account_user, account: account, user: create(:user, email: 'recepcao@clinica.com.br'), role: :agent)
  end

  it 'returns the sign-up e-mail, managers and administrators, without Auris or agents' do
    expect(described_class.for(account)).to contain_exactly('contato@clinica.com.br', 'dono@clinica.com.br', 'admin@clinica.com.br')
  end
end
