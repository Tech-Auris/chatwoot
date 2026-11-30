require 'rails_helper'

RSpec.describe Flows::MigrateAutomationsJob do
  let(:account) { create(:account, locale: 'en') }

  after { Current.reset }

  it 'is enqueued when the flow builder is turned on and when a standalone rule is created afterwards' do
    expect { enable_flow_builder(account) }.to have_enqueued_job(described_class).with(account)
    expect { create(:automation_rule, account: account) }.to have_enqueued_job(described_class).with(account)
  end

  it 'brings every standalone rule into a flow' do
    rule = create(:automation_rule, account: account, name: 'Etiqueta VIP', event_name: 'conversation_created',
                                    actions: [{ action_name: 'add_label', action_params: ['vip'] }])
    enable_flow_builder(account)
    described_class.perform_now(account)

    expect(account.automation_rules.standalone).to be_empty
    expect(rule.reload.flow.name).to eq('Etiqueta VIP')
  end

  it 'leaves the rules alone while the flow builder is off' do
    create(:automation_rule, account: account)
    described_class.perform_now(account)

    expect(account.automation_rules.standalone.count).to eq(1)
  end
end
