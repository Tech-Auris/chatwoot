require 'rails_helper'

RSpec.describe VirtualClinicAgent do
  let(:account) { create(:account) }

  it 'keeps the Auris keys for Clara, Helena and Luciano' do
    agent = build(:virtual_clinic_agent, account: account, key: 'manager', origin: :clinic)

    expect(agent).not_to be_valid
    expect(agent.errors[:key]).to be_present
  end

  it 'needs a simple key, unique in the account' do
    create(:virtual_clinic_agent, account: account, key: 'financeiro')

    expect(build(:virtual_clinic_agent, account: account, key: 'financeiro')).not_to be_valid
    expect(build(:virtual_clinic_agent, account: account, key: 'Fin anceiro!')).not_to be_valid
    expect(build(:virtual_clinic_agent, key: 'financeiro')).to be_valid
  end

  it 'needs a job title for the agents the clinic creates, not for Clara, Helena and Luciano' do
    expect(build(:virtual_clinic_agent, account: account, title: '')).not_to be_valid
    expect(build(:virtual_clinic_agent, account: account, key: 'secretary', origin: :auris, title: nil)).to be_valid
  end
end
