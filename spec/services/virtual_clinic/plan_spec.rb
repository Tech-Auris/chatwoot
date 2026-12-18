require 'rails_helper'

RSpec.describe VirtualClinic::Plan do
  let(:account) { create(:account) }

  it 'is Free until the account has the Padrão flag' do
    expect(described_class.name(account)).to eq('free')
    expect(described_class.locks(account).values).to all(be(true))
  end

  it 'is Padrão with erp_enabled' do
    allow(account).to receive(:has_attribute?).and_call_original
    allow(account).to receive(:has_attribute?).with(:erp_enabled).and_return(true)
    allow(account).to receive(:[]).and_call_original
    allow(account).to receive(:[]).with(:erp_enabled).and_return(true)

    expect(described_class.standard?(account)).to be(true)
    expect(described_class.locks(account).values).to all(be(false))
  end

  it 'refuses an unknown feature' do
    expect { described_class.allows?(account, 'teleport') }.to raise_error(ArgumentError)
  end
end
