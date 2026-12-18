require 'rails_helper'

RSpec.describe VirtualClinic::TeamInbox do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:user) { create(:user, account: account) }
  let(:other) { create(:user, account: account) }

  def thread_for(person, persona, read_at: nil)
    VirtualClinicThread.create!(account: account, user: person, persona: persona, last_read_at: read_at)
  end

  it 'gives the last message and the answers after the last read of each teammate' do
    thread = thread_for(user, :manager, read_at: 1.hour.ago)
    thread.messages.create!(role: :assistant, status: :done, content: 'antiga', created_at: 2.hours.ago)
    thread.messages.create!(role: :user, status: :done, content: 'E o caixa?')
    thread.messages.create!(role: :assistant, status: :done, content: 'Fechei o caixa de hoje.')
    thread.messages.create!(role: :assistant, status: :pending)

    entry = described_class.for(account: account, user: user)['manager']

    expect(entry[:unread_count]).to eq(1)
    expect(entry[:last_message]).to include(role: 'assistant', preview: 'Fechei o caixa de hoje.')
  end

  it 'only looks at the conversations of the person' do
    thread_for(other, :secretary).messages.create!(role: :assistant, status: :done, content: 'Oi')

    expect(described_class.for(account: account, user: user)).to eq({})
  end
end
