require 'rails_helper'

RSpec.describe DashboardMigration::RunJob do
  let(:account) { create(:account) }
  let(:run) { account.dashboard_migration_runs.create!(apply: false) }
  let(:data) { DashboardMigration::Source.normalize('clinica' => [{ 'id' => SecureRandom.uuid, 'nome_assistente' => 'Clara' }]) }

  it 'stores the report of a dry-run without saving the import' do
    allow(DashboardMigration::Source).to receive(:from_db).with(account.id).and_return(data)

    described_class.perform_now(run)

    expect(run.reload).to have_attributes(status: 'done', error: nil)
    expect(run.report['counts']).to eq('Assistente IA' => { 'criados' => 1 })
    expect(run.pending_changes).to eq(1)
    expect(account.reload.account_ai_profile).to be_nil
  end

  it 'saves the import when the run applies' do
    run.update!(apply: true)
    allow(DashboardMigration::Source).to receive(:from_db).and_return(data)

    described_class.perform_now(run)

    expect(account.reload.account_ai_profile.assistant_name).to eq('Clara')
  end

  it 'marks the run as failed when the Dashboard cannot be read' do
    allow(DashboardMigration::Source).to receive(:from_db).and_raise(PG::ConnectionBad, 'could not connect')

    described_class.perform_now(run)

    expect(run.reload).to have_attributes(status: 'failed', error: 'PG::ConnectionBad: could not connect')
  end
end
