require 'rails_helper'

RSpec.describe VirtualClinic::AgentProvisioner do
  let(:account) { create(:account, virtual_clinic_enabled: true) }

  it 'creates Clara, Helena and Luciano with the names and switches the clinic chose' do
    team = { 'manager' => { 'name' => 'Marta' }, 'marketing' => { 'enabled' => false } }
    VirtualClinicLayout.new(account: account, layout: { 'team' => team }).save!(validate: false)

    described_class.ensure!(account.reload)

    agents = account.virtual_clinic_agents.order(:id).map { |agent| agent.slice(:key, :name, :enabled, :origin) }
    expect(agents).to eq([
                           { 'key' => 'secretary', 'name' => 'Clara', 'enabled' => true, 'origin' => 'auris' },
                           { 'key' => 'manager', 'name' => 'Marta', 'enabled' => true, 'origin' => 'auris' },
                           { 'key' => 'marketing', 'name' => 'Luciano', 'enabled' => false, 'origin' => 'auris' }
                         ])
    expect(account.virtual_clinic_agents.find_by(key: 'manager').delegates_to).to eq(%w[secretary marketing])
  end

  it 'runs any number of times without duplicating or overwriting' do
    described_class.ensure!(account)
    account.virtual_clinic_agents.find_by(key: 'secretary').update!(name: 'Clarinha')

    described_class.ensure!(account)

    expect(account.virtual_clinic_agents.count).to eq(3)
    expect(account.virtual_clinic_agents.find_by(key: 'secretary').name).to eq('Clarinha')
  end

  it 'gives each one the job title and the look the clinic picked in the editor' do
    look = { 'sheet' => '8_pessoas/pessoa_03.png' }
    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'manager' => { 'avatar' => look } } }).save!(validate: false)

    described_class.ensure!(account.reload)

    titles = account.virtual_clinic_agents.order(:id).pluck(:key, :title)
    expect(titles).to eq([%w[secretary Recepção], %w[manager Gerente], %w[marketing Marketing]])
    expect(account.virtual_clinic_agents.find_by(key: 'manager').avatar).to eq(look)
    expect(VirtualClinic::Persona.new('manager', account: account).as_json).to include(title: 'Gerente', avatar: look)
  end
end
