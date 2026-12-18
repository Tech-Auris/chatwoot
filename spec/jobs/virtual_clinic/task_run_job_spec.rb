require 'rails_helper'

RSpec.describe VirtualClinic::TaskRunJob do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:run) do
    account.virtual_clinic_routine_runs.create!(kind: :task, status: :running, agent_key: 'manager', user: user, prompt: 'Analise')
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
    allow(VirtualClinic::AnswerService).to receive(:new) do |answer, **|
      double(perform: answer.update!(status: :done, content: 'Análise pronta.', cost_usd: 0.05)) # rubocop:disable RSpec/VerifiedDoubles
    end
  end

  it 'runs the task with the bigger budget and notifies the person when it ends' do
    described_class.perform_now(run.id)

    expect(run.reload).to have_attributes(status: 'done', result: 'Análise pronta.')
    expect(VirtualClinic::AnswerService).to have_received(:new).with(anything, hash_including(budget: VirtualClinic::Limits.task_tool_calls))
    expect(user.notifications.last).to have_attributes(notification_type: 'auris_agents_update', primary_actor: run)
  end

  it 'does not run a task already stopped' do
    run.update!(status: :cancelled)

    described_class.perform_now(run.id)

    expect(VirtualClinic::AnswerService).not_to have_received(:new)
  end
end
