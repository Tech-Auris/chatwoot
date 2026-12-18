require 'rails_helper'

RSpec.describe VirtualClinic::Activity do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:user) { create(:user, account: account) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :manager) }
  let(:answer) { thread.messages.create!(role: :assistant, status: :pending) }

  before { allow(ActionCable.server).to receive(:broadcast) }

  it 'keeps the run going for whoever reloads the page, and forgets it when it ends' do
    activity = described_class.new(answer)
    activity.step!(:thinking, VirtualClinic::ActivityLabels::UNDERSTANDING, agent_key: 'manager')
    activity.step!(:asking, VirtualClinic::ActivityLabels::ASKING, agent_key: 'manager', label_args: { name: 'Clara', extra: 'x' })

    runs = described_class.running(user: user, thread: thread)
    expect(runs.size).to eq(1)
    steps = runs.first['steps']
    expect(steps.map { |step| step['state'] }).to eq(%w[thinking asking])
    expect(steps.first['finished_at']).to be_present
    expect(steps.last['label_args']).to eq('name' => 'Clara')

    activity.finish!('done', agent_key: 'manager')
    expect(described_class.running(user: user, thread: thread)).to eq([])
  end

  it 'labels each tool from a fixed table, with a fallback' do
    expect(VirtualClinic::ActivityLabels.for_tool('agendamentos_resumo')).to eq('AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE')
    expect(VirtualClinic::ActivityLabels.for_tool('ferramenta_nova')).to eq('AURIS_AGENTS.ACTIVITY.WORKING')
    expect(VirtualClinic::ActivityLabels.for_tool(VirtualClinic::ToolPolicy.write_tools.first))
      .to eq('AURIS_AGENTS.ACTIVITY.WAITING_APPROVAL')
  end
end
