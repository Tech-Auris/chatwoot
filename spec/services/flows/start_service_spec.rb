require 'rails_helper'

RSpec.describe Flows::StartService do
  let(:account) { create(:account, locale: 'en', ai_status_uses_attribute: true) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:flow) do
    published_flow(account: account, trigger: { type: 'manual' },
                   nodes: [{ id: 'q', type: 'question', data: { content: 'Nome?', target: { type: 'contact_name' } } }, { id: 'e', type: 'end' }],
                   edges: [%w[start out q], %w[q answered e], %w[q invalid e]])
  end

  before { enable_flow_builder(account) }

  after { Current.reset }

  def in_flow?(value)
    rule = create(:automation_rule, account: account, event_name: 'conversation_updated',
                                    conditions: [{ attribute_key: 'flow_active', filter_operator: 'equal_to', values: [value], query_operator: nil }],
                                    actions: [{ action_name: 'add_label', action_params: ['x'] }])
    AutomationRules::ConditionsFilterService.new(rule, conversation.reload).perform
  end

  it '"Em fluxo" is true while a flow conducts the conversation and false parked on the Secretária' do
    expect(in_flow?('true')).to be(false)
    described_class.new(flow: flow, conversation: conversation, started_by: :manual).perform
    expect(in_flow?('true')).to be(true)
    expect(in_flow?('false')).to be(false)

    conversation.active_flow_execution.update!(status: :waiting, waiting_for: 'secretary')
    expect(in_flow?('false')).to be(true)
  end

  it '"Iniciar fluxo" starts the flow from an automation' do
    rule = create(:automation_rule, account: account, event_name: 'conversation_updated',
                                    actions: [{ action_name: 'start_flow', action_params: [flow.id] }])
    AutomationRules::ActionService.new(rule, account, conversation).perform
    run_flow_jobs

    expect(conversation.active_flow_execution).to have_attributes(started_by: 'automation', waiting_for: 'reply')
    expect(conversation.messages.outgoing.last.content).to eq('Nome?')
  end

  it 'renders {{appointment.*}} in messages from the next open appointment' do
    create(:appointment, account: account, conversation: conversation, contact: conversation.contact, status: :scheduled,
                         scheduled_for: Time.zone.parse('2030-03-05 13:30 UTC'), professional_name: 'Dra. Ana')
    message = create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :outgoing,
                               content: 'Dia {{appointment.date}} com {{appointment.professional_name}}')
    expect(message.content).to eq('Dia 05/03 com Dra. Ana')
  end
end
