require 'rails_helper'
require Rails.root.join('db/migrate/20261209100000_enable_retrospective_2026_for_existing_accounts.rb')

# Runs in plain SQL, before the billing columns exist, so it must not load Account.
RSpec.describe EnableRetrospective2026ForExistingAccounts do
  let!(:account) { create(:account) }
  let(:other_feature) { Featurable::FEATURE_LIST.first['name'] }

  before do
    account.disable_features!('retrospective_2026')
    account.enable_features!(other_feature)
  end

  it 'turns the retrospective on and keeps the other flags' do
    migration = described_class.new
    migration.verbose = false
    migration.up

    account.reload
    expect(account.feature_enabled?('retrospective_2026')).to be(true)
    expect(account.feature_enabled?(other_feature)).to be(true)
  end
end
