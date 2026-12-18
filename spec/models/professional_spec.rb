require 'rails_helper'

RSpec.describe Professional do
  let(:account) { create(:account) }

  it 'reuses the account specialties case-insensitively, up to 5' do
    create(:professional, account: account, specialty_names: ['Dermatologia'])
    professional = create(:professional, account: account, specialty_names: %w[dermatologia Pediatria])

    expect(account.specialties.pluck(:name)).to contain_exactly('Dermatologia', 'Pediatria')
    expect(professional.specialties.map(&:name)).to contain_exactly('Dermatologia', 'Pediatria')
    expect(build(:professional, account: account, specialty_names: %w[A B C D E F])).not_to be_valid
  end

  it 'needs an explicit age range and keeps the Dashboard list limits' do
    expect(build(:professional, age_scope: 'range')).not_to be_valid
    expect(build(:professional, age_scope: 'range', min_age: 18, max_age: 10)).not_to be_valid
    expect(build(:professional, age_scope: 'range', min_age: 0, max_age: 12)).to be_valid
    expect(build(:professional, education: Array.new(7, 'x'))).not_to be_valid
  end
end
