require 'rails_helper'

# End to end through the real dispatcher: a patient's message → FlowClaimListener (sync) →
# Flows::StartService → Flows::RunJob → blocks. Covers the epic's "nunca dois bots" invariants.
RSpec.describe Flows::Runner do
  let(:account) { create(:account, locale: 'en', ai_status_uses_attribute: true) }
  let(:inbox) { create(:inbox, account: account, secretary_enabled: true, channel: create(:channel_api, account: account)) }
  let(:contact) { create(:contact, account: account) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox) }
  let(:ai_user) { create(:user, account: account, role: :agent, name: 'IA | Auris') }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:team) { create(:team, account: account, name: 'Recepção') }

  let(:menu_nodes) do
    [
      { id: 'n_menu', type: 'menu', data: { name: 'Menu', content: 'Como podemos ajudar?',
                                            options: [{ id: 'a', title: 'Agendar consulta', aliases: ['agendar'] },
                                                      { id: 'b', title: 'Valores e convênios', aliases: ['convênio'] }] } },
      { id: 'n_secretary', type: 'secretary', data: { name: 'Secretária' } },
      { id: 'n_transfer', type: 'transfer', data: { team_id: team.id, message: 'Vou te passar para a recepção' } }
    ]
  end
  let(:menu_edges) do
    [%w[start out n_menu], %w[n_menu opt_a n_secretary], %w[n_menu opt_b n_transfer], %w[n_menu invalid n_transfer],
     %w[n_secretary transferred n_transfer]]
  end
  let(:clinic_trigger) { { type: 'conversation_started', inbox_scope: 'selected', inbox_ids: [inbox.id] } }

  before do
    InstallationConfig.where(name: 'SECRETARY_AI_USER_ID').first_or_create!(value: ai_user.id.to_s, locked: false)
    GlobalConfig.clear_cache
    create(:account_secretary, account: account, secretary_version: create(:secretary_version))
    enable_flow_builder(account)
  end

  after { Current.reset }

  def patient_says(content)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, message_type: :incoming, content: content)
  end

  def agent_says(content, sender: agent)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: sender, message_type: :outgoing, content: content)
  end

  def flow_messages
    conversation.messages.outgoing.where(private: false).select(&:sent_by_flow?)
  end

  def execution
    conversation.flow_executions.order(:id).last
  end

  describe 'the attendance stays with the Secretária' do
    it 'does nothing to a conversation when no flow matches' do
      expect { patient_says('Oi') }.not_to have_enqueued_job(Flows::RunJob)

      expect(conversation.flow_executions).to be_empty
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'runs background flows without taking the conversation over, several at a time' do
      2.times do |index|
        published_flow(account: account, trigger: clinic_trigger,
                       nodes: [{ id: 'n_crm', type: 'crm_action', data: { actions: [{ action_name: 'add_label', action_params: ["l#{index}"] }] } },
                               { id: 'n_end', type: 'end' }],
                       edges: [%w[start out n_crm], %w[n_crm out n_end]])
      end
      patient_says('Oi')
      run_flow_jobs

      expect(conversation.flow_executions.pluck(:ended_reason, :takeover)).to eq([['closed', false], ['closed', false]])
      expect(conversation.reload.label_list).to contain_exactly('l0', 'l1')
      expect(conversation.ai_enabled).to be(true)
      expect(conversation.messages.activity.where("content LIKE '%IA%'")).to be_empty
    end

    it 'ends as an error with its reason when the Encerrar says so' do
      published_flow(account: account, trigger: clinic_trigger,
                     nodes: [{ id: 'n_end', type: 'end', data: { error: true, error_message: 'Parceiro recusou {{contact.name}}' } }],
                     edges: [%w[start out n_end]])
      patient_says('Oi')
      run_flow_jobs

      expect(execution).to have_attributes(status: 'failed', ended_reason: 'ended_with_error')
      expect(execution.events.find_by(kind: 'end_error').data['message']).to eq("Parceiro recusou #{contact.name}")
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'sends a template without buttons and goes on, keeping the AI on' do
      published_flow(account: account, trigger: clinic_trigger,
                     nodes: [{ id: 'n_tpl', type: 'template', data: { inbox_id: inbox.id, template_name: 'aviso', body_text: 'Olá!' } },
                             { id: 'n_end', type: 'end' }],
                     edges: [%w[start out n_tpl], %w[n_tpl out n_end]])
      patient_says('Oi')
      run_flow_jobs

      expect(flow_messages.map(&:content)).to eq(['Olá!'])
      expect(execution).to have_attributes(status: 'completed', takeover: false)
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'sends a Mensagem through another inbox and goes on there, giving back the conversation it held' do
      other_inbox = create(:inbox, account: account, channel: create(:channel_api, account: account), name: 'Recepção')
      published_flow(account: account, trigger: clinic_trigger,
                     nodes: [{ id: 'n_q', type: 'question', data: { content: 'Seu nome?', target: { type: 'contact_name' } } },
                             { id: 'n_msg', type: 'message',
                               data: { inbox_id: other_inbox.id, messages: [{ kind: 'text', content: 'Oi pela recepção' }] } },
                             { id: 'n_q2', type: 'question', data: { content: 'Qual o melhor horário?', target: { type: 'contact_name' } } },
                             { id: 'n_end', type: 'end' }],
                     edges: [%w[start out n_q], %w[n_q answered n_msg], %w[n_q invalid n_end], %w[n_msg out n_q2],
                             %w[n_q2 answered n_end], %w[n_q2 invalid n_end]])
      patient_says('Oi')
      run_flow_jobs
      expect(conversation.reload.ai_enabled).to be(false)

      patient_says('Maria Souza')
      run_flow_jobs

      run = FlowExecution.last
      moved = run.conversation
      expect(moved.inbox).to eq(other_inbox)
      expect(moved.messages.outgoing.pluck(:content)).to eq(['Oi pela recepção', 'Qual o melhor horário?'])
      expect(run).to have_attributes(status: 'waiting', takeover: true)
      expect(conversation.reload.ai_enabled).to be(true)
      expect(run.events.pluck(:kind)).to include('inbox_switched')
    end

    it 'never runs in WhatsApp groups' do
      published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger)
      conversation.update!(group_type: :group)
      patient_says('Oi')

      expect(conversation.flow_executions).to be_empty
    end
  end

  describe 'a clinic flow that starts with a menu' do
    let!(:flow) { published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger) }

    it 'takes the conversation over and turns the AI off before the message webhook is enqueued' do
      webhook_states = []
      allow(Rails.configuration.dispatcher.async_dispatcher).to receive(:dispatch).and_wrap_original do |original, name, *args|
        webhook_states << conversation.reload.ai_enabled if name == Events::Types::MESSAGE_CREATED && args.last[:message].incoming?
        original.call(name, *args)
      end

      patient_says('Oi')

      expect(webhook_states).to eq([false])
      expect(execution).to have_attributes(flow: flow, takeover: true, ai_enabled_before: true)
    end

    it 'sends a numbered menu, recognizes the reply and hands to the Secretária with the AI on' do
      patient_says('Oi')
      run_flow_jobs

      expect(flow_messages.last.content).to include('1 - Agendar consulta', '2 - Valores e convênios')
      expect(execution).to have_attributes(status: 'waiting', waiting_for: 'reply', current_node_id: 'n_menu')

      patient_says('1')
      run_flow_jobs

      expect(execution).to have_attributes(status: 'waiting', waiting_for: 'secretary', current_node_id: 'n_secretary')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'matches an "aceita também" word and transfers to the team with the AI off' do
      patient_says('Oi')
      run_flow_jobs
      patient_says('quero saber do convenio')
      run_flow_jobs

      expect(execution).to have_attributes(status: 'completed', ended_reason: 'handed_to_team')
      expect(conversation.reload).to have_attributes(team_id: team.id, ai_enabled: false)
      expect(flow_messages.last.content).to eq('Vou te passar para a recepção')
    end

    it 'repeats the menu on an invalid reply and follows "Outra resposta" after the attempts' do
      patient_says('Oi')
      run_flow_jobs
      3.times do
        patient_says('xyz')
        run_flow_jobs
      end

      expect(execution.ended_reason).to eq('handed_to_team')
      expect(execution.events.where(kind: 'invalid_reply').count).to eq(3)
    end

    it 'processes the same reply once even when the job runs twice' do
      patient_says('Oi')
      run_flow_jobs
      patient_says('2')
      job_args = [execution.id, { 'kind' => 'message' }]
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear
      2.times { Flows::RunJob.perform_now(*job_args) }

      expect(flow_messages.count { |message| message.content == 'Vou te passar para a recepção' }).to eq(1)
    end

    it 'does not let a second run take the conversation over while one holds it' do
      patient_says('Oi')
      run_flow_jobs
      holder = execution
      Flows::StartService.new(flow: flow, conversation: conversation, started_by: :manual).perform
      run_flow_jobs

      expect(execution.reload.ended_reason).to eq('busy')
      expect(holder.reload).to be_waiting
      expect(holder.events.pluck(:kind)).to include('start_ignored')
    end

    it 'ends when an agent answers, keeps the AI off and sends nothing else' do
      patient_says('Oi')
      run_flow_jobs
      agent_says('Oi, sou a Ana')
      count = flow_messages.size
      patient_says('1')
      run_flow_jobs

      expect(execution.reload).to have_attributes(status: 'completed', ended_reason: 'human_replied')
      expect(conversation.reload.ai_enabled).to be(false)
      expect(flow_messages.size).to eq(count)
    end

    it 'ends with the AI on when someone turns the AI on outside the Secretária block' do
      patient_says('Oi')
      run_flow_jobs
      conversation.reload.set_ai_status!(true)

      expect(execution.reload.ended_reason).to eq('ai_enabled_elsewhere')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'restores the AI when the conversation is resolved outside the Secretária block' do
      patient_says('Oi')
      run_flow_jobs
      conversation.reload.resolved!

      expect(execution.reload.ended_reason).to eq('resolved')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'keeps running the version it started on after a new version is published' do
      patient_says('Oi')
      started_on = execution.flow_version_id
      flow.update!(draft_graph: flow_graph(menu_nodes, menu_edges))
      Flows::PublishService.new(flow).perform

      expect(flow.reload.published_version_id).not_to eq(started_on)
      expect(execution.reload.flow_version_id).to eq(started_on)
    end

    it 'ends every execution when the flag is turned off, restoring the AI' do
      patient_says('Oi')
      run_flow_jobs
      perform_enqueued_jobs(only: Flows::DisableAccountJob) { account.disable_features!('flow_builder') }

      expect(execution.reload.ended_reason).to eq('flag_disabled')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'enters the flow when the patient reopens a resolved conversation' do
      patient_says('Oi')
      run_flow_jobs
      conversation.reload.resolved!
      patient_says('Voltei')

      expect(conversation.flow_executions.count).to eq(2)
      expect(execution.flow).to eq(flow)
    end
  end

  describe 'parked on the Secretária' do
    before do
      published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger)
      patient_says('Oi')
      run_flow_jobs
      patient_says('1')
      run_flow_jobs
    end

    it 'follows "Quando a Secretária transferir" when the AI goes off by someone else' do
      conversation.reload.set_ai_status!(false)
      run_flow_jobs

      expect(execution.reload).to have_attributes(ended_reason: 'handed_to_team')
      expect(conversation.reload.team_id).to eq(team.id)
      expect(execution.events.pluck(:kind)).to include('secretary_transferred')
    end

    it 'ends untouched when the transfer output is not connected' do
      version_graph = flow_graph(menu_nodes, menu_edges - [%w[n_secretary transferred n_transfer]])
      execution.flow_version.update_columns(graph: version_graph) # rubocop:disable Rails/SkipsModelValidations
      conversation.reload.set_ai_status!(false)
      run_flow_jobs

      expect(execution.reload.ended_reason).to eq('secretary_transferred')
      expect(conversation.reload.team_id).to be_nil
    end

    it 'does not end on the Secretária\'s own messages' do
      agent_says('Claro! Qual dia?', sender: ai_user)

      expect(execution.reload).to be_waiting
    end

    it 'ends on an agent message without touching the AI' do
      agent_says('Assumo daqui')

      expect(execution.reload.ended_reason).to eq('human_replied')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'ends without touching the AI when resolved' do
      conversation.reload.resolved!

      expect(execution.reload.ended_reason).to eq('resolved')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'gave the conversation back: another flow can take it over and, when it ends, the Secretária has it again' do
      parked = execution
      expect(parked.takeover).to be(false)
      confirmation = published_flow(account: account, trigger: { type: 'manual' },
                                    nodes: [{ id: 'n_q', type: 'question', data: { content: 'Confirma?', target: { type: 'contact_name' } } },
                                            { id: 'n_end', type: 'end', data: { message: 'Até logo' } }],
                                    edges: [%w[start out n_q], %w[n_q answered n_end], %w[n_q invalid n_end]])
      rule = create(:automation_rule, account: account, event_name: 'conversation_updated',
                                      actions: [{ action_name: 'start_flow', action_params: [confirmation.id] }])
      AutomationRules::ActionService.new(rule, account, conversation).perform
      run_flow_jobs

      expect(execution).to have_attributes(flow_id: confirmation.id, takeover: true)
      expect(conversation.reload.ai_enabled).to be(false)
      expect(parked.reload).to be_waiting

      patient_says('Ana Souza')
      run_flow_jobs

      expect(execution.reload.ended_reason).to eq('closed')
      expect(conversation.reload.ai_enabled).to be(true)
    end
  end

  describe 'safety nets' do
    it 'stops a loop without waits at 50 blocks with a private note' do
      flow = create(:flow, account: account, trigger: clinic_trigger)
      graph = flow_graph([{ id: 'n_a', type: 'condition', data: { branches: [] } }], [%w[start out n_a], %w[n_a else n_a]])
      flow.update!(draft_graph: graph)
      version = flow.versions.create!(number: 1, graph: graph, trigger: flow.trigger, settings: flow.settings, published_at: Time.current)
      flow.update!(published_version: version, status: :active)

      patient_says('Oi')
      run_flow_jobs

      expect(execution.reload.ended_reason).to eq('loop_limit')
      expect(conversation.messages.where(private: true).last.content).to include(flow.name)
    end

    it 'times out a reply wait through the sweep and uses the flow default destination' do
      published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger)
      patient_says('Oi')
      run_flow_jobs

      travel 31.minutes do
        Flows::TriggerDueExecutionsJob.perform_now
        run_flow_jobs
      end

      expect(execution.reload.ended_reason).to eq('no_reply')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'expires a wait overdue by more than 3 days instead of firing late' do
      published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger)
      patient_says('Oi')
      run_flow_jobs

      travel 4.days do
        Flows::TriggerDueExecutionsJob.perform_now
        run_flow_jobs
      end

      expect(execution.reload.ended_reason).to eq('expired')
    end

    it 'ends a run that died while executing' do
      published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger)
      patient_says('Oi')
      execution.update_columns(status: FlowExecution.statuses[:executing], updated_at: 20.minutes.ago) # rubocop:disable Rails/SkipsModelValidations

      Flows::TriggerDueExecutionsJob.perform_now

      expect(execution.reload.ended_reason).to eq('error')
    end
  end

  describe 'Executar fluxo' do
    let(:ask_name) { { id: 'n_name', type: 'question', data: { content: 'Qual seu nome?', target: { type: 'contact_name' } } } }
    let!(:called) do
      published_flow(account: account, trigger: { type: 'manual' }, nodes: [ask_name, { id: 'n_end', type: 'end' }],
                     edges: [%w[start out n_name], %w[n_name answered n_end], %w[n_name invalid n_end]])
    end

    def caller_flow(first_nodes, first_edges, called_id: called.id)
      published_flow(account: account, trigger: clinic_trigger,
                     nodes: first_nodes + [{ id: 'n_sub', type: 'subflow', data: { flow_id: called_id } },
                                           { id: 'n_back', type: 'message', data: { messages: [{ kind: 'text', content: 'Voltei' }] } },
                                           { id: 'n_fail', type: 'message', data: { messages: [{ kind: 'text', content: 'Falhou' }] } },
                                           { id: 'n_end', type: 'end' }],
                     edges: first_edges + [%w[n_sub done n_back], %w[n_sub failed n_fail], %w[n_back out n_end], %w[n_fail out n_end]])
    end

    it 'runs the called flow, holding the conversation through it, and goes on by Concluído' do
      main = caller_flow([{ id: 'n_hi', type: 'question', data: { content: 'Posso ajudar?', target: { type: 'contact_name' } } }],
                         [%w[start out n_hi], %w[n_hi answered n_sub], %w[n_hi invalid n_end]])
      patient_says('Oi')
      run_flow_jobs
      patient_says('Sim')
      run_flow_jobs

      expect(flow_messages.map(&:content)).to eq(['Posso ajudar?', 'Qual seu nome?'])
      main_run = main.executions.last
      expect([conversation.reload.ai_enabled, main_run.waiting_for, main_run.takeover, called.executions.last.takeover])
        .to eq([false, 'subflow', false, true])

      patient_says('Ana')
      run_flow_jobs

      expect(flow_messages.map(&:content)).to eq(['Posso ajudar?', 'Qual seu nome?', 'Voltei'])
      expect(main_run.reload).to have_attributes(status: 'completed')
      expect(main_run.events.where(kind: 'subflow_finished').pick(:data)).to include('status' => 'completed')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'goes on by Erro when the called flow fails or cannot start' do
      failing = published_flow(account: account, trigger: { type: 'manual' },
                               nodes: [{ id: 'n_end', type: 'end', data: { error: true } }], edges: [%w[start out n_end]])
      caller_flow([], [%w[start out n_sub]], called_id: failing.id)
      patient_says('Oi')
      run_flow_jobs

      expect(flow_messages.map(&:content)).to eq(['Falhou'])
      expect(failing.executions.last.status).to eq('failed')
    end

    it 'ends both runs when an agent answers while the called flow waits' do
      main = caller_flow([], [%w[start out n_sub]])
      patient_says('Oi')
      run_flow_jobs
      agent_says('Deixa comigo')

      expect(called.executions.last.reload.ended_reason).to eq('human_replied')
      expect(main.executions.last.reload).to have_attributes(status: 'completed', ended_reason: 'human_replied')
      expect(conversation.reload.ai_enabled).to be(false)
    end
  end
end
