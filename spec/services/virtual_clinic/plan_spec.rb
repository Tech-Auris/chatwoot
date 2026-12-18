require 'rails_helper'

RSpec.describe VirtualClinic::Plan do
  it 'is Free without the Clínica Virtual' do
    account = create(:account, virtual_clinic_enabled: false)

    expect(described_class.name(account)).to eq('free')
    expect(described_class.locks(account).values).to all(be(true))
  end

  it 'is Padrão with the Clínica Virtual on' do
    account = create(:account, virtual_clinic_enabled: true)

    expect(described_class.standard?(account)).to be(true)
    expect(described_class.locks(account).values).to all(be(false))
  end

  it 'refuses an unknown feature' do
    expect { described_class.allows?(create(:account), 'teleport') }.to raise_error(ArgumentError)
  end
end
