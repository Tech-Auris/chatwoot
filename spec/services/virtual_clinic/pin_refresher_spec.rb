require 'rails_helper'

RSpec.describe VirtualClinic::PinRefresher do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true, reporting_timezone: 'America/Sao_Paulo') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :manager) }
  let(:mcp) { instance_double(VirtualClinic::McpClient) }
  let(:chat) { double('chat') } # rubocop:disable RSpec/VerifiedDoubles
  let(:message) do
    travel_to(Time.zone.parse('2026-12-10 12:00 -03:00')) do
      thread.messages.create!(
        role: :assistant, status: :done, content: 'Leads da semana.',
        tool_calls: [{ 'name' => 'funil_resumo', 'arguments' => { 'desde' => '2026-12-03', 'ate' => '2026-12-10', 'origem' => 'google' } },
                     { 'name' => 'lembrar', 'arguments' => { 'texto' => 'x' } }],
        attachments: [{ 'type' => 'bar', 'title' => 'Leads', 'labels' => %w[seg ter], 'series' => [{ 'name' => 'Leads', 'data' => [4, 7] }] }]
      )
    end
  end
  let(:pin) { account.virtual_clinic_pins.create!(user: user, **VirtualClinic::PinBuilder.new(message, 0).attributes) }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account, settings: { 'api_key' => 'clinic-key' })
    allow(VirtualClinic::McpClient).to receive(:new).and_return(mcp)
    allow(mcp).to receive(:call).and_return('{"leads":[5,9]}')
    allow(Llm::Config).to receive(:with_api_key).with('clinic-key').and_yield(double(chat: chat)) # rubocop:disable RSpec/VerifiedDoubles
    allow(chat).to receive_messages(with_instructions: chat)
    allow(chat).to receive(:with_tools) do |tool|
      allow(chat).to receive(:ask) { tool.execute(type: 'bar', title: 'x', labels: %w[seg ter], series: [{ 'name' => 'Leads', 'data' => [5, 9] }]) }
      chat
    end
  end

  it 'keeps the queries and the look of the chart, never its numbers' do
    expect(pin.queries).to eq([{ 'tool' => 'funil_resumo', 'arguments' => { 'origem' => 'google' }, 'offsets' => { 'desde' => -7, 'ate' => 0 } }])
    expect(pin.attributes.to_json).not_to include('[4,7]')
  end

  it 'asks again with the window moved to the day it opens, as the person looking' do
    pin
    result = travel_to(Time.zone.parse('2026-12-11 09:00 -03:00')) { described_class.new(pin, user).perform }

    expect(mcp).to have_received(:call).with('funil_resumo', { 'origem' => 'google', 'desde' => '2026-12-04', 'ate' => '2026-12-11',
                                                               'account_id' => account.id })
    expect(result[:chart]).to include('title' => 'Leads', 'series' => [{ 'name' => 'Leads', 'data' => [5, 9] }])
  end

  it 'refuses when the profile of the person looking hides a tool of the card' do
    pin.update!(queries: [{ 'tool' => 'buscar_contato', 'arguments' => {}, 'offsets' => {} }])
    agent = create(:user, account: account, role: :agent)
    profile = create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    expect(described_class.new(pin, agent).perform).to eq(error: 'not_allowed')
    expect(mcp).not_to have_received(:call)
  end
end
