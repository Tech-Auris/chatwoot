require 'rails_helper'

RSpec.describe AutomationRules::AppointmentUpcomingJob do
  let(:account) { create(:account, locale: 'en') }
  let(:conversation) { create(:conversation, account: account) }
  let!(:appointment) do
    create(:appointment, account: account, conversation: conversation, contact: conversation.contact, scheduled_for: 24.hours.from_now - 5.minutes,
                         status: :scheduled)
  end
  let!(:rule) do
    create(:automation_rule, account: account, event_name: 'appointment_upcoming', execution_delay: 24 * 60, conditions: [],
                             actions: [{ action_name: 'add_label', action_params: ['lembrete'] }])
  end

  before { enable_flow_builder(account) }

  it 'runs the rule once per appointment when it is N hours away' do
    2.times { described_class.perform_now }

    expect(conversation.reload.label_list).to eq(['lembrete'])
    expect(AutomationRulePendingExecution.where(automation_rule: rule, episode_key: "appointment:#{appointment.id}").count).to eq(1)
  end

  it 'skips appointments not yet in the window and accounts without the flow builder' do
    appointment.update!(scheduled_for: 30.hours.from_now)
    described_class.perform_now
    expect(conversation.reload.label_list).to be_empty

    appointment.update!(scheduled_for: 24.hours.from_now - 5.minutes)
    account.disable_features!('flow_builder')
    described_class.perform_now
    expect(conversation.reload.label_list).to be_empty
  end

  it 'is a valid rule even with conditions a delayed rule would refuse' do
    rule.assign_attributes(conditions: [{ attribute_key: 'flow_active', filter_operator: 'equal_to', values: ['false'], query_operator: nil }])
    expect(rule).to be_valid
  end
end
