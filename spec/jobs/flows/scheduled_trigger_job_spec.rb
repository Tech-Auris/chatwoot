require 'rails_helper'

RSpec.describe Flows::ScheduledTriggerJob do
  let(:account) { create(:account, locale: 'en', reporting_timezone: 'America/Sao_Paulo') }
  let(:label) { create(:label, account: account, title: 'retorno') }
  let(:conversation) { create(:conversation, account: account) }
  let!(:flow) do
    enable_flow_builder(account)
    published_flow(account: account, trigger: { type: 'scheduled', schedule: { time: '09:00', days: [1], label_ids: [label.id] } },
                   nodes: [{ id: 'n_crm', type: 'crm_action', data: { actions: [{ action_name: 'add_label', action_params: ['lembrado'] }] } },
                           { id: 'n_end', type: 'end' }],
                   edges: [%w[start out n_crm], %w[n_crm out n_end]])
  end

  before { conversation.update!(label_list: ['retorno']) }

  after { Current.reset }

  it 'runs once per day at the time, for the contacts of the audience' do
    monday = Time.find_zone('America/Sao_Paulo').local(2026, 11, 30, 9, 3)
    travel_to(monday) do
      2.times { described_class.perform_now }
      run_flow_jobs
    end

    expect(flow.executions.count).to eq(1)
    expect(conversation.reload.label_list).to include('lembrado')
  end

  it 'does not run on other weekdays or before the time' do
    travel_to(Time.find_zone('America/Sao_Paulo').local(2026, 11, 30, 8, 55)) { described_class.perform_now }
    travel_to(Time.find_zone('America/Sao_Paulo').local(2026, 12, 1, 9, 3)) { described_class.perform_now }

    expect(flow.executions).to be_empty
  end
end
