require 'rails_helper'

RSpec.describe VirtualClinic::AnswerService do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :secretary) }
  let(:question) { thread.messages.create!(role: :user, status: :done, content: 'Quem você está atendendo agora?') }
  let(:answer) { thread.messages.create!(role: :assistant, status: :pending) }
  let(:mcp) { instance_double(VirtualClinic::McpClient) }
  let(:chat) { double('chat') } # rubocop:disable RSpec/VerifiedDoubles
  let(:reply) { 'Agora estou com **7 pacientes**.' }
  let(:tool_definitions) do
    %w[atendimento_agora funil_resumo buscar_conversas].map do |name|
      { 'name' => name, 'description' => name, 'inputSchema' => { 'type' => 'object', 'properties' => { 'account_id' => {} } } }
    end
  end
  let(:end_message_callbacks) { [] }

  # One OpenAI call ending, as RubyLLM reports it to on_end_message.
  def openai_call(input:, output:, cached: nil)
    end_message_callbacks.last.call(RubyLLM::Message.new(role: :assistant, content: 'x', input_tokens: input, output_tokens: output,
                                                         cached_tokens: cached))
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account, settings: { 'api_key' => 'clinic-key' })
    allow(VirtualClinic::McpClient).to receive(:new).and_return(mcp)
    allow(mcp).to receive(:tools).and_return(tool_definitions)
    context = double('context', chat: chat) # rubocop:disable RSpec/VerifiedDoubles
    allow(Llm::Config).to receive(:with_api_key).with('clinic-key').and_yield(context)
    allow(chat).to receive_messages(with_instructions: chat, with_tools: chat, add_message: chat)
    allow(chat).to receive(:on_tool_call).and_yield(double(name: 'atendimento_agora', arguments: { 'account_id' => 1 })) # rubocop:disable RSpec/VerifiedDoubles
    allow(chat).to receive(:on_end_message) { |&block| (end_message_callbacks << block) && chat }
    allow(chat).to receive(:ask).with(question.content) do
      openai_call(input: 900, output: 120)
      double(content: reply) # rubocop:disable RSpec/VerifiedDoubles
    end
  end

  it 'answers with the clinic key and the persona tools only, and pushes the answer to the user' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)

    described_class.new(answer).perform

    expect(answer.reload).to have_attributes(status: 'done', content: reply, input_tokens: 900, output_tokens: 120, model: 'gpt-4.1-mini',
                                             llm_calls: 1)
    expect(answer.tool_calls.map { |call| call.slice('name', 'arguments') }).to eq([{ 'name' => 'atendimento_agora', 'arguments' => {} }])
    expect(chat).to have_received(:with_tools) { |*tools|
      expect(tools.map(&:name)).to eq(%w[atendimento_agora buscar_conversas render_chart lembrar])
    }
    expect(ActionCableBroadcastJob).to have_been_enqueued.with([user.pubsub_token], 'virtual_clinic.message.updated',
                                                               hash_including('id' => answer.id, 'account_id' => account.id))
  end

  it 'lets the manager ask the secretary, but not the other way around' do
    offered = []
    allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat }
    manager_thread = VirtualClinicThread.create!(account: account, user: user, persona: :manager)
    manager_thread.messages.create!(role: :user, status: :done, content: question.content)
    manager_answer = manager_thread.messages.create!(role: :assistant, status: :pending)

    described_class.new(manager_answer).perform
    described_class.new(answer).perform

    expect(offered.first).to include('perguntar_secretary')
    expect(offered.last).not_to include('perguntar_secretary', 'perguntar_manager')
  end

  it 'does not offer a teammate the person in the conversation cannot talk to' do
    offered = []
    allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat }
    agent = create(:user, account: account, role: :agent)
    profile = create(:access_profile, account: account, permissions: { 'ai_team.manager' => true })
    account.account_users.find_by(user: agent).update!(access_profile: profile)
    manager_thread = VirtualClinicThread.create!(account: account, user: agent, persona: :manager)
    manager_thread.messages.create!(role: :user, status: :done, content: question.content)

    described_class.new(manager_thread.messages.create!(role: :assistant, status: :pending)).perform

    expect(offered.first).not_to include('perguntar_secretary', 'perguntar_marketing')
  end

  it 'answers a teammate without asking anyone and without pushing it to the chat' do
    described_class.new(answer, delegated: true).perform

    expect(answer.reload.status).to eq('done')
    expect(ActionCableBroadcastJob).not_to have_been_enqueued
  end

  it 'streams the text as it is written, at most every 150 ms' do
    service = described_class.new(answer)
    allow(service).to receive(:monotonic_now).and_return(0.0, 0.05, 0.2)
    allow(chat).to receive(:ask).with(question.content) do |_content, &block|
      ['Agora ', 'estou ', 'com 7.'].each { |text| block.call(double(content: text)) } # rubocop:disable RSpec/VerifiedDoubles
      double(content: 'Agora estou com 7.', input_tokens: 1, output_tokens: 1) # rubocop:disable RSpec/VerifiedDoubles
    end
    allow(ActionCable.server).to receive(:broadcast)

    service.perform

    deltas = []
    expect(ActionCable.server).to have_received(:broadcast).with(user.pubsub_token,
                                                                 hash_including(event: 'virtual_clinic.message.delta')).twice do |_, payload|
      deltas << payload[:data][:content]
    end
    expect(deltas).to eq(['Agora ', 'Agora estou com 7.'])
  end

  it 'keeps the charts with the answer' do
    allow(ActionCable.server).to receive(:broadcast)
    manager_thread = VirtualClinicThread.create!(account: account, user: user, persona: :manager)
    manager_thread.messages.create!(role: :user, status: :done, content: question.content)
    manager_answer = manager_thread.messages.create!(role: :assistant, status: :pending)
    allow(chat).to receive(:with_tools) do |*tools|
      tools.find { |tool| tool.name == 'render_chart' }.execute(type: 'bar', title: 'Leads', labels: %w[out nov],
                                                                series: [{ 'name' => 'Leads', 'data' => [40, 52] }])
      chat
    end

    described_class.new(manager_answer).perform

    charts = manager_answer.reload.attachments.reject { |item| item['type'] == 'sources' }
    expect(charts).to eq([{ 'type' => 'bar', 'title' => 'Leads', 'labels' => %w[out nov], 'series' => [{ 'name' => 'Leads', 'data' => [40, 52] }] }])
  end

  it 'replays the earlier turns as history' do
    question && answer.update!(status: :done, content: 'Olá!')
    follow_up = thread.messages.create!(role: :user, status: :done, content: 'E os follow-ups?')
    next_answer = thread.messages.create!(role: :assistant, status: :pending)
    allow(chat).to receive(:ask).with('E os follow-ups?') { double(content: reply, input_tokens: 1, output_tokens: 1) } # rubocop:disable RSpec/VerifiedDoubles

    described_class.new(next_answer).perform

    expect(next_answer.reload.status).to eq('done')
    expect(follow_up).to be_persisted

    expect(chat).to have_received(:add_message).with(role: :user, content: 'Quem você está atendendo agora?')
    expect(chat).to have_received(:add_message).with(role: :assistant, content: 'Olá!')
  end

  it 'adds up every OpenAI call of the answer and prices the cached input apart' do
    allow(chat).to receive(:ask).with(question.content) do
      openai_call(input: 3000, output: 50)
      end_message_callbacks.last.call(RubyLLM::Message.new(role: :tool, content: '{"total":7}', tool_call_id: 'call_1'))
      openai_call(input: 1000, cached: 2000, output: 120)
      double(content: reply) # rubocop:disable RSpec/VerifiedDoubles
    end

    described_class.new(answer).perform

    # gpt-4.1-mini: 4000 × US$0.40 + 2000 cached × US$0.10 + 170 out × US$1.60, per million tokens
    expect(answer.reload).to have_attributes(llm_calls: 2, input_tokens: 4000, cached_tokens: 2000, output_tokens: 170,
                                             cost_usd: BigDecimal('0.002072'))
  end

  it 'retries once on an empty answer, then gives up with a friendly message, keeping what both tries spent' do
    allow(chat).to receive(:ask) do
      openai_call(input: 500, output: 0)
      double(content: '') # rubocop:disable RSpec/VerifiedDoubles
    end

    described_class.new(answer).perform

    expect(chat).to have_received(:ask).twice
    expect(answer.reload).to have_attributes(status: 'failed', content: described_class::EMPTY_ANSWER, llm_calls: 2, input_tokens: 1000)
  end

  it 'keeps what an answer spent before it failed' do
    allow(chat).to receive(:ask) do
      openai_call(input: 700, output: 10)
      raise RubyLLM::Error.new(nil, 'timeout')
    end

    described_class.new(answer).perform

    expect(answer.reload).to have_attributes(status: 'failed', content: described_class::DATA_UNAVAILABLE, llm_calls: 1, input_tokens: 700,
                                             output_tokens: 10)
  end

  it 'tells the clinic to check its key when OpenAI refuses it' do
    allow(chat).to receive(:ask).and_raise(RubyLLM::UnauthorizedError.new(nil, 'bad key'))

    described_class.new(answer).perform

    expect(answer.reload).to have_attributes(status: 'failed', content: described_class::KEY_REFUSED, llm_calls: 0, cost_usd: 0)
  end

  it 'fails softly when the MCP is down' do
    allow(mcp).to receive(:tools).and_raise(VirtualClinic::McpClient::Error, 'connection refused')

    described_class.new(answer).perform

    expect(answer.reload).to have_attributes(status: 'failed', content: described_class::DATA_UNAVAILABLE)
  end

  it 'answers as an agent the clinic created, with the tools of its skills and its own instructions' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
    instructions = []
    allow(chat).to receive(:with_instructions) { |text| (instructions << text) && chat }
    offered = []
    allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat }
    agent = create(:virtual_clinic_agent, account: account, key: 'financeiro', name: 'Fina', instructions: 'Fale de valores.')
    skill = account.virtual_clinic_skills.create!(origin: :clinic, key: 'valores', name: 'Valores', tool_keys: %w[funil_resumo])
    agent.agent_skills.create!(skill: skill)
    clinic_thread = VirtualClinicThread.current_for(account: account, user: user, persona: 'financeiro')
    clinic_thread.messages.create!(role: :user, status: :done, content: question.content)
    clinic_answer = clinic_thread.messages.create!(role: :assistant, status: :pending)

    described_class.new(clinic_answer).perform

    expect(clinic_answer.reload.status).to eq('done')
    expect(offered.first).to eq(%w[funil_resumo perguntar_secretary perguntar_manager perguntar_marketing render_chart lembrar
                                   buscar_historico esquecer criar_rotina tarefa_em_segundo_plano])
    expect(instructions.first).to include('Você é Fina', 'criado pela própria clínica', '## Instruções da clínica', 'Fale de valores.')
  end

  context 'when the person presses Stop' do
    let(:tool_call) { double(name: 'atendimento_agora', arguments: {}) } # rubocop:disable RSpec/VerifiedDoubles

    after { Redis::Alfred.delete(VirtualClinic::Stop.key(answer.id)) }

    it 'ends before the next tool call and keeps the answer as cancelled' do
      callbacks = []
      allow(chat).to receive(:on_tool_call) { |&block| (callbacks << block) && chat }
      allow(chat).to receive(:ask).with(question.content) do
        callbacks.last.call(tool_call)
        VirtualClinic::Stop.request!(answer.id)
        callbacks.last.call(tool_call)
        double(content: reply) # rubocop:disable RSpec/VerifiedDoubles
      end

      described_class.new(answer).perform

      expect(answer.reload).to have_attributes(status: 'cancelled', content: described_class::STOPPED)
      expect(answer.tool_calls.size).to eq(1)
    end

    it 'does not call OpenAI when stopped before it started' do
      VirtualClinic::Stop.request!(answer.id)

      described_class.new(answer).perform

      expect(answer.reload.status).to eq('cancelled')
      expect(chat).not_to have_received(:ask)
    end
  end

  it 'offers sem_novidade only to a silent routine run' do
    offered = []
    allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat }
    run = VirtualClinicRoutineRun.create!(account: account, user: user, agent_key: 'secretary', kind: :routine, prompt: 'x')

    described_class.new(answer, run: run, silent: true).perform
    described_class.new(answer, run: run).perform

    expect(offered.first).to include('sem_novidade')
    expect(offered.last).not_to include('sem_novidade')
  end

  it 'offers background tasks only on the Padrão plan' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)
    offered = []
    allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat }

    described_class.new(answer).perform
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
    described_class.new(answer).perform

    expect(offered.first).not_to include('tarefa_em_segundo_plano')
    expect(offered.last).to include('tarefa_em_segundo_plano')
  end

  context 'with write actions on the Padrão plan' do
    let(:offered) { [] }

    before do
      allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
      allow(chat).to receive(:with_tools) { |*tools| (offered << tools) && chat }
    end

    it 'offers them as proposals only, never as MCP tools that write' do
      tool_definitions << { 'name' => 'agendar_mensagem', 'description' => 'x', 'inputSchema' => { 'type' => 'object', 'properties' => {} } }

      described_class.new(answer).perform

      writes = offered.first.select { |tool| tool.name == 'agendar_mensagem' }
      expect(writes.map(&:class)).to eq([VirtualClinic::ProposeActionTool])
      expect(offered.first.map(&:name)).to include('criar_follow_up', 'adicionar_etiqueta', 'transferir_conversa')
    end

    it 'discards the pending requests of an answer that was stopped' do
      pending = account.virtual_clinic_pending_actions.create!(user: user, message: answer, agent_key: 'secretary',
                                                               action_key: 'adicionar_etiqueta', params: {}, original_params: {})
      VirtualClinic::Stop.request!(answer.id)

      described_class.new(answer).perform

      expect(pending.reload).to be_discarded
    ensure
      Redis::Alfred.delete(VirtualClinic::Stop.key(answer.id))
    end
  end

  it 'adds the sources footer from the tools called, not from the text' do
    tool_definitions.first['inputSchema']['properties']['desde'] = { 'type' => 'string' }

    described_class.new(answer).perform

    sources = answer.reload.attachments.find { |item| item['type'] == 'sources' }
    expect(sources['items'].first).to include('tool' => 'atendimento_agora', 'from' => be_present, 'to' => be_present)
  end

  it 'tells every agent not to invent numbers' do
    expect(VirtualClinic::Persona::AURIS_RULES).to include('Nunca invente número', 'não conferido', 'não encontrou')
  end

  it 'checks for a correction after answering a question that sounds like one' do
    question.update!(content: 'Não é assim, prefiro em tópicos.')
    allow(chat).to receive(:ask).and_return(double(content: 'Combinado.')) # rubocop:disable RSpec/VerifiedDoubles

    expect { described_class.new(answer).perform }.to have_enqueued_job(VirtualClinic::CorrectionJob).with(answer.id)
  end

  it 'does not check an ordinary question' do
    expect { described_class.new(answer).perform }.not_to have_enqueued_job(VirtualClinic::CorrectionJob)
  end

  context 'when handing a question down to other teammates' do
    let(:offered) { [] }

    before { allow(chat).to receive(:with_tools) { |*tools| (offered << tools.map(&:name)) && chat } }

    def asked_by(parent, persona)
      child = VirtualClinicThread.create!(account: account, user: user, persona: persona, parent_message: parent)
      child.messages.create!(role: :user, status: :done, content: question.content)
      child.messages.create!(role: :assistant, status: :pending)
    end

    it 'lets the teammate asked hand it on once more, never back up the chain' do
      manager_thread = VirtualClinicThread.create!(account: account, user: user, persona: :manager)
      manager_answer = manager_thread.messages.create!(role: :assistant, status: :pending)
      marketing_answer = asked_by(manager_answer, :marketing)

      described_class.new(marketing_answer, delegated: true).perform

      expect(offered.first).not_to include('perguntar_manager')
    end

    it 'stops at two hops' do
      manager_thread = VirtualClinicThread.create!(account: account, user: user, persona: :manager)
      first = asked_by(manager_thread.messages.create!(role: :assistant, status: :pending), :marketing)
      second = asked_by(first, :manager)

      described_class.new(second, delegated: true).perform

      expect(offered.first.grep(/\Aperguntar_/)).to be_empty
    end
  end

  describe 'what the agents are doing (T01c)' do
    let(:events) { [] }

    before do
      allow(ActionCable.server).to receive(:broadcast) do |_token, payload|
        events << payload[:data] if payload[:event] == VirtualClinic::Activity::EVENT
      end
    end

    it 'shows understanding, then each tool by its label, then done, and keeps the labels on the answer' do
      described_class.new(answer).perform

      expect(events.map { |event| event.values_at('state', 'label_key') }).to eq(
        [%w[thinking AURIS_AGENTS.ACTIVITY.UNDERSTANDING], %w[tool AURIS_AGENTS.ACTIVITY.CHECKING_CONVERSATIONS], ['done', nil]]
      )
      expect(events.map { |event| event['run_id'] }.uniq).to eq([answer.id])
      expect(events.first['conversation']).to eq('type' => 'ai_thread', 'id' => thread.id)
      call = answer.reload.tool_calls.first
      expect(call).to include('label_key' => 'AURIS_AGENTS.ACTIVITY.CHECKING_CONVERSATIONS')
      expect(call['duration_ms']).to be_a(Integer)
    end

    it 'never sends the tool arguments nor the question, and logs no personal data' do
      allow(chat).to receive(:on_tool_call).and_yield(
        double(name: 'buscar_contato', arguments: { 'account_id' => 1, 'nome' => 'Paciente Fictícia', 'telefone' => '11999990000' }) # rubocop:disable RSpec/VerifiedDoubles
      )
      logs = []
      allow(Rails.logger).to receive(:info) { |line| logs << line }

      described_class.new(answer).perform

      sent = events.to_json + logs.join
      expect(sent).not_to include('Paciente Fictícia')
      expect(sent).not_to include('11999990000')
      expect(sent).not_to include(question.content)
      expect(events.flat_map { |event| event['label_args'].keys }).to be_empty
    end

    it 'marks an answer stopped by the person' do
      VirtualClinic::Stop.request!(answer.id)

      described_class.new(answer).perform

      expect(events.last['state']).to eq('stopped')
    end

    it 'sends nothing for a teammate asked along the way, besides its own tool steps' do
      described_class.new(answer, delegated: true).perform

      expect(events.map { |event| event['state'] }).to eq(['tool'])
    end
  end
end
