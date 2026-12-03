require 'rails_helper'

RSpec.describe Flows::AssistantService do
  let(:account) { create(:account) }
  let(:flow) { create(:flow, account: account, name: 'Boas-vindas') }
  let(:chat) { double('chat') } # rubocop:disable RSpec/VerifiedDoubles
  let(:answer) { { 'reply' => 'Pronto.', 'graph_json' => '', 'trigger_json' => '' } }
  let(:messages) { [{ role: 'user', content: 'Oi' }, { role: 'assistant', content: 'Olá' }, { role: 'user', content: 'Crie um fluxo' }] }
  let(:service) { described_class.new(flow, messages: messages) }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account, settings: { 'api_key' => 'account-key' })
    allow(Llm::Config).to receive(:with_api_key).with('account-key').and_yield(double(chat: chat)) # rubocop:disable RSpec/VerifiedDoubles
    allow(chat).to receive_messages(with_instructions: chat, with_schema: chat, add_message: chat)
    allow(chat).to receive(:ask).with('Crie um fluxo').and_return(double(content: answer)) # rubocop:disable RSpec/VerifiedDoubles
  end

  it 'answers on the account key with the flow, its executions and the account references in the instructions' do
    create(:label, account: account, title: 'paciente-novo')
    result = service.perform

    expect(result.reply).to eq('Pronto.')
    expect(result.graph).to be_nil
    expect(chat).to have_received(:with_instructions).with(include('Boas-vindas', 'paciente-novo', 'Execuções recentes'))
    expect(chat).to have_received(:add_message).twice
  end

  it 'proposes a whole graph, keeping the Início and flagging what blocks publishing' do
    answer['graph_json'] = {
      nodes: [{ id: 'start', type: 'start' }, { id: 'n_msg', type: 'message', data: { messages: [{ id: 'm1', kind: 'text', content: 'Oi' }] } }],
      edges: [{ id: 'e1', source: 'start', sourceHandle: 'out', target: 'n_msg' }]
    }.to_json
    result = service.perform

    expect(result.graph['nodes'].map { |node| node['id'] }).to eq(%w[start settings n_msg])
    expect(result.graph['nodes'].last['position']).to eq('x' => 0, 'y' => 0)
    expect(result.issues).to include(include(code: 'missing_edge', node_id: 'n_msg'))
  end

  it 'reports a missing or refused key without calling twice' do
    allow(chat).to receive(:ask).and_raise(RubyLLM::UnauthorizedError.new(nil, 'bad key'))
    expect(service.perform.error).to eq('key_refused')

    account.hooks.destroy_all
    expect(described_class.new(flow, messages: messages).perform.error).to eq('no_key')
  end
end
