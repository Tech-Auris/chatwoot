require 'rails_helper'

RSpec.describe VirtualClinic::RoutineRunner do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true, reporting_timezone: 'America/Sao_Paulo') }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:routine) do
    account.virtual_clinic_routines.create!(owner: owner, agent_key: 'manager', prompt: 'Resumo das faltas de ontem',
                                            schedule: { 'kind' => 'daily', 'time' => '08:00' })
  end

  before do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  def answer_with(content, status: :done, cost: 0.0123)
    allow(VirtualClinic::AnswerService).to receive(:new) do |answer, **|
      double(perform: answer.update!(status: status, content: content, cost_usd: cost)) # rubocop:disable RSpec/VerifiedDoubles
    end
  end

  it 'answers in the owner chat with the agent, keeps the cost and notifies' do
    answer_with('Ontem foram 3 faltas.')

    run = described_class.new(routine).perform

    expect(run).to have_attributes(status: 'done', kind: 'routine', result: 'Ontem foram 3 faltas.', cost_usd: 0.0123)
    thread = VirtualClinicThread.current_for(account: account, user: owner, persona: 'manager')
    expect(thread.messages.pluck(:content, :run_id)).to eq([['Resumo das faltas de ontem', run.id], ['Ontem foram 3 faltas.', run.id]])
    expect(owner.notifications.last).to have_attributes(notification_type: 'auris_agents_update', primary_actor: run)
    expect(routine.reload.as_json[:cost_usd]).to eq(0.0123)
  end

  it 'pauses the routine after 3 failures in a row' do
    answer_with('Não consegui.', status: :failed)

    3.times { described_class.new(routine.reload).perform }

    expect(routine.reload).to have_attributes(status: 'paused', consecutive_failures: 3)
  end

  it 'turns the routine off when the owner leaves the account' do
    account.account_users.find_by(user: owner).destroy!

    expect(described_class.new(routine.reload).perform).to be_nil
    expect(routine.reload.status).to eq('disabled')
  end

  it 'keeps a stopped run as cancelled, without a notification nor a failure' do
    answer_with('Resposta interrompida.', status: :cancelled)

    run = described_class.new(routine).perform

    expect(run.status).to eq('cancelled')
    expect(owner.notifications).to be_empty
    expect(routine.reload.consecutive_failures).to eq(0)
  end

  context 'with a silent routine' do
    before { routine.update!(silent: true) }

    it 'keeps a run with nothing new in the history, without a notification' do
      allow(VirtualClinic::AnswerService).to receive(:new) do |answer, **options|
        expect(options).to include(silent: true)
        VirtualClinicRoutineRun.find(answer.run_id).update!(details: { 'no_update' => true })
        double(perform: answer.update!(status: :done, content: 'Sem novidade.')) # rubocop:disable RSpec/VerifiedDoubles
      end

      run = described_class.new(routine).perform

      expect(run.status).to eq('no_update')
      expect(owner.notifications).to be_empty
      expect(account.virtual_clinic_routine_runs.where(routine: routine).pluck(:status)).to eq(['no_update'])
    end

    it 'notifies when there is something new' do
      answer_with('Ontem foram 3 faltas.')

      expect(described_class.new(routine).perform.status).to eq('done')
      expect(owner.notifications.last.notification_type).to eq('auris_agents_update')
    end
  end
end
