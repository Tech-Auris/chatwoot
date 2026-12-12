require 'rails_helper'

RSpec.describe Accounts::ClienteInboxesCheck do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let!(:listed_enabled) { create(:inbox, account: account, secretary_enabled: true) }
  let!(:listed_disabled) { create(:inbox, account: account, secretary_enabled: false) }
  let!(:unlisted_enabled) { create(:inbox, account: account, secretary_enabled: true) }
  let!(:foreign_inbox) { create(:inbox, account: other_account, secretary_enabled: true) }
  let(:csv_path) { Rails.root.join('tmp', "cliente_inboxes_#{SecureRandom.hex(4)}.csv") }

  before do
    CSV.open(csv_path, 'w') do |csv|
      csv << %w[id chatwoot_account_id chatwoot_inbox_id]
      csv << [account.id, account.id, "#{listed_enabled.id}, #{listed_disabled.id},#{foreign_inbox.id},999999"]
      csv << [other_account.id, other_account.id, foreign_inbox.id.to_s]
      csv << [999_999, 999_999, '1']
    end
  end

  after { FileUtils.rm_f(csv_path) }

  it 'reports, per account, the listed inboxes that are off, the enabled ones left out and the ids outside the account' do
    first, second, third = described_class.new(csv_path: csv_path).perform

    expect(first).to have_attributes(account_id: account.id, listed_disabled: [listed_disabled.id],
                                     enabled_unlisted: [unlisted_enabled.id], not_in_account: [foreign_inbox.id, 999_999])
    expect(first.status).to eq(
      "listadas no Supabase e desligadas no AurisChat: #{listed_disabled.id}; ligadas no AurisChat e fora da lista: #{unlisted_enabled.id}; " \
      "inexistentes ou de outra conta: #{foreign_inbox.id},999999"
    )
    expect(second.status).to eq('ok')
    expect(third.status).to eq('conta não encontrada')
    expect([first, second, third].map(&:divergent?)).to eq([true, false, true])
  end

  it 'changes nothing' do
    expect { described_class.new(csv_path: csv_path).perform }.not_to(change { listed_disabled.reload.secretary_enabled })
  end
end
