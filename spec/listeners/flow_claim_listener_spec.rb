require 'rails_helper'

RSpec.describe FlowClaimListener do
  let(:account) { create(:account, locale: 'en') }
  let!(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:contact) { create(:contact, account: account, phone_number: '+5511988887777') }
  let(:pipeline) { create(:pipeline, account: account) }
  let(:stage) { pipeline.stages.first }

  after { Current.reset }

  it '"Contato no pipeline" runs for a contact without a conversation and opens one to message them' do
    enable_flow_builder(account)
    published_flow(account: account, trigger: { type: 'pipeline_stage', pipeline_stage_ids: [stage.id] }, settings: { default_inbox_id: inbox.id },
                   nodes: [{ id: 'n_msg', type: 'message', data: { messages: [{ id: 'b', kind: 'text', content: 'Bem-vindo' }] } },
                           { id: 'n_end', type: 'end' }],
                   edges: [%w[start out n_msg], %w[n_msg out n_end]])

    Pipelines::AddContactService.new(pipeline: pipeline, contact: contact, stage: stage, source: :manual).perform
    run_flow_jobs

    expect(contact.conversations.count).to eq(1)
    expect(contact.conversations.first.messages.outgoing.last.content).to eq('Bem-vindo')
  end
end
