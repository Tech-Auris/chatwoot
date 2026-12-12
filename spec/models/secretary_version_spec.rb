require 'rails_helper'

RSpec.describe SecretaryVersion do
  it 'generates a signing secret of its own' do
    first = create(:secretary_version)
    second = create(:secretary_version)

    expect(first.secret).to be_present
    expect(first.secret).not_to eq(second.secret)
  end

  it 'replaces the secret on reset' do
    version = create(:secretary_version)

    expect { version.reset_secret! }.to(change { version.reload.secret })
  end
end
