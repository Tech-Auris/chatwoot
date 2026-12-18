require 'rails_helper'

RSpec.describe VirtualClinic::SearchHistoryTool do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:current) { VirtualClinicThread.create!(account: account, user: user, persona: :secretary) }
  let(:tool) { described_class.new(thread: current) }

  def said(content, user: self.user, account: self.account, at: 40.days.ago)
    thread = VirtualClinicThread.create!(account: account, user: user, persona: :manager, created_at: at)
    thread.messages.create!(role: :assistant, status: :done, content: content, created_at: at)
  end

  it 'finds an old fact with its date, as data, with a link to the conversation' do
    said('Combinamos que a meta de agendamentos de janeiro é 120.', at: Time.zone.local(2026, 11, 3, 15))

    result = tool.execute(termo: 'meta de agendamentos')

    expect(result).to include(VirtualClinic::DataBlock::OPEN, '03/11/2026', 'Helena', 'meta de agendamentos de janeiro é 120',
                              "/app/accounts/#{account.id}/virtual-clinic?member=manager")
  end

  it 'never finds what another person or another account said' do
    said('Senha do wifi da recepção é segredo', user: create(:user, account: account))
    other_account = create(:account)
    said('Senha do wifi da recepção é segredo', account: other_account, user: create(:user, account: other_account))

    expect(tool.execute(termo: 'wifi da recepção')).to eq('Nada encontrado nas conversas anteriores.')
  end

  it 'treats % and _ as plain text and asks for at least 3 letters' do
    said('Desconto de 10% no retorno')

    expect(tool.execute(termo: '%%%')).to eq('Nada encontrado nas conversas anteriores.')
    expect(tool.execute(termo: 'ab')).to include(:error)
  end
end
