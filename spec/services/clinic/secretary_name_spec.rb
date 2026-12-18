require 'rails_helper'

RSpec.describe Clinic::SecretaryName do
  let(:account) { create(:account) }
  let(:secretary) { -> { VirtualClinic::Persona.find!('secretary', account: account.reload) } }

  def save_layout(name)
    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'secretary' => { 'name' => name, 'x' => 1, 'y' => 1 } } })
                       .save!(validate: false)
  end

  it 'gives the Clínica virtual secretary the AI assistant name, over the one typed in the editor' do
    save_layout('Bia')
    expect(secretary.call.name).to eq('Bia')

    create(:account_ai_profile, account: account, assistant_name: 'Joana')
    expect(secretary.call.name).to eq('Joana')
  end

  it 'saves a new name on the profile, creating it when the account has none, and the Clínica virtual follows' do
    described_class.new(account).update!(' Joana ')

    expect(account.reload.account_ai_profile.assistant_name).to eq('Joana')
    expect(secretary.call.name).to eq('Joana')
  end

  it 'moves the name typed in the Clínica virtual editor to the profile, and shows it back in the layout' do
    create(:account_ai_profile, account: account, assistant_name: 'Clara')
    layout = { 'team' => { 'secretary' => { 'name' => 'Joana', 'x' => 1 }, 'manager' => { 'name' => 'Marta' } } }

    stored = described_class.new(account).take_from_layout!(layout)

    expect(stored['team']).to eq('secretary' => { 'x' => 1 }, 'manager' => { 'name' => 'Marta' })
    expect(account.reload.account_ai_profile.assistant_name).to eq('Joana')
    expect(described_class.new(account).fill_layout(stored).dig('team', 'secretary', 'name')).to eq('Joana')
  end

  it 'leaves the name in the layout while the account has no AI profile' do
    layout = { 'team' => { 'secretary' => { 'name' => 'Bia' } } }

    expect(described_class.new(account).take_from_layout!(layout)).to eq(layout)
    expect(account.reload.account_ai_profile).to be_nil
  end
end
