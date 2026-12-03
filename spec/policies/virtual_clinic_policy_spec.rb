require 'rails_helper'

RSpec.describe VirtualClinicPolicy, type: :policy do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:agent) { create(:user, account: account, role: :agent) }

  def policy_for(user)
    described_class.new({ user: user, account: account, account_user: account.account_users.find_by(user: user) }, :virtual_clinic)
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  it 'opens the page to every role when the account is released' do
    expect([admin, manager, agent].map { |user| policy_for(user).show? }).to all(be(true))
  end

  it 'closes the page to everyone when the account is not released' do
    account.update!(virtual_clinic_enabled: false)

    expect(policy_for(admin).show?).to be(false)
    expect(policy_for(admin).chat_with?('secretary')).to be(false)
    expect(policy_for(admin).sees?('secretary')).to be(false)
  end

  it 'lets administrators and managers talk to every teammate by default, and agents to none' do
    personas = %w[secretary manager marketing]

    expect(personas.map { |persona| policy_for(admin).chat_with?(persona) }).to all(be(true))
    expect(personas.map { |persona| policy_for(manager).chat_with?(persona) }).to all(be(true))
    expect(personas.map { |persona| policy_for(agent).chat_with?(persona) }).to all(be(false))
    expect(policy_for(agent).ai_team_manager?).to be(false)
    expect(policy_for(agent).update_layout?).to be(false)
  end

  it 'keeps Clara on the map for everyone and hides the others from who cannot talk to them' do
    expect(policy_for(agent).sees?('secretary')).to be(true)
    expect(policy_for(agent).sees?('manager')).to be(false)
    expect(policy_for(agent).sees?('marketing')).to be(false)
  end

  it 'follows the access profile of the member' do
    profile = create(:access_profile, account: account, permissions: { 'ai_team.secretary' => true, 'ai_team.manager' => true })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    expect(policy_for(agent).chat_with?('secretary')).to be(true)
    expect(policy_for(agent).sees?('manager')).to be(true)
    expect(policy_for(agent).sees?('marketing')).to be(false)
  end

  it 'lets a manager profile take a teammate away, but never from administrators' do
    profile = create(:access_profile, account: account, base_role: :manager, permissions: { 'ai_team.marketing' => false })
    account.account_users.find_by(user: manager).update!(access_profile: profile)

    expect(policy_for(manager).sees?('marketing')).to be(false)
    expect(policy_for(admin).chat_with?('marketing')).to be(true)
  end

  it 'needs the Clínica virtual menu in the profile' do
    profile = create(:access_profile, account: account, permissions: { 'module.virtual_clinic' => false, 'ai_team.secretary' => true })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    expect(policy_for(agent).chat_with?('secretary')).to be(false)
  end

  it 'reports the AI assistant as missing before the OpenAI key' do
    account.update!(mcp_enabled: false)

    expect(policy_for(admin).chat_with?('secretary')).to be(false)
    expect(policy_for(admin).access?('secretary')).to be(true)
    expect(policy_for(admin).missing_requirement).to eq('mcp')
  end

  it 'requires the clinic own OpenAI key' do
    account.hooks.where(app_id: 'openai').delete_all

    expect(policy_for(admin).chat_with?('secretary')).to be(false)
    expect(policy_for(admin).missing_requirement).to eq('openai_key')
  end

  it 'uses one OpenAI key, the clinic integration, for every AI teammate' do
    key = account.hooks.find_by(app_id: 'openai').settings['api_key']

    expect(described_class.openai_api_key(account)).to eq(key)
  end
end
