require 'rails_helper'

RSpec.describe AccountAiProfile do
  it 'takes one restriction per line and comma-separated languages from Super Admin' do
    profile = build(:account_ai_profile, restrictions_text: "NUNCA dar diagnóstico\n\n  SEMPRE confirmar o horário  ", languages_text: 'pt-BR, en')

    expect(profile.restrictions).to eq(['NUNCA dar diagnóstico', 'SEMPRE confirmar o horário'])
    expect(profile.languages).to eq(%w[pt-BR en])
  end

  it 'allows one per account' do
    profile = create(:account_ai_profile)

    expect(build(:account_ai_profile, account: profile.account)).not_to be_valid
  end
end
