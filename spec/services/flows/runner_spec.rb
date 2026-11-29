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

  describe 'default "Atendimento" flow' do
    it 'is seeded once, published and active' do
      account.disable_features!('flow_builder')
      enable_flow_builder(account)

      flows = account.flows.where(system_key: Flow::DEFAULT_ATTENDANCE)
      expect(flows.count).to eq(1)
      expect(flows.first).to be_active
      expect(flows.first.published_version.number).to eq(1)
    end

    it 'keeps today\'s behaviour: the Secretária gets the first message with the AI on and nothing else happens' do
      webhook_states = []
      allow(Rails.configuration.dispatcher.async_dispatcher).to receive(:dispatch).and_wrap_original do |original, name, *args|
        webhook_states << conversation.reload.ai_enabled if name == Events::Types::MESSAGE_CREATED
        original.call(name, *args)
      end

      expect { patient_says('Oi') }.not_to have_enqueued_job(Flows::RunJob)

      expect(webhook_states).to eq([true])
      expect(conversation.reload.ai_enabled).to be(true)
      expect(execution).to have_attributes(status: 'waiting', waiting_for: 'secretary', current_node_id: 'n_secretary')
      expect(conversation.messages.activity).to be_empty
      expect(execution.events.pluck(:kind)).to include('secretary_direct')
    end

    it 'does not start in an inbox the Secretária does not serve' do
      inbox.update!(secretary_enabled: false)
      patient_says('Oi')

      expect(conversation.flow_executions).to be_empty
    end

    it 'does not turn the AI on for a contact with the AI off, and creates nothing' do
      conversation.update!(ai_enabled: false)
      patient_says('Oi')

      expect(conversation.flow_executions).to be_empty
      expect(conversation.reload.ai_enabled).to be(false)
    end

    it 'paused: conversations parked on the Secretária end untouched and new ones behave as without flows' do
      patient_says('Oi')
      default_flow = account.flows.find_by(system_key: Flow::DEFAULT_ATTENDANCE)
      default_flow.update!(status: :paused)
      Flows::FinishService.new(execution, :flow_stopped).perform

      expect(execution).to have_attributes(status: 'stopped', ended_reason: 'flow_stopped')
      expect(conversation.reload.ai_enabled).to be(true)
    end

    it 'never runs in WhatsApp groups' do
      conversation.update!(group_type: :group)
      patient_says('Oi')

      expect(conversation.flow_executions).to be_empty
    end
  end

  describe 'a clinic flow that starts with a menu' do
    let!(:flow) { published_flow(account: account, nodes: menu_nodes, edges: menu_edges, trigger: clinic_trigger) }

    it 'wins over the default flow and turns the AI off before the message webhook is enqueued' do
      webhook_states = []
      allow(Rails.configuration.dispatcher.async_dispatcher).to receive(:dispatch).and_wrap_original do |original, name, *args|
        webhook_states << conversation.reload.ai_enabled if name == Events::Types::MESSAGE_CREATED && args.last[:message].incoming?
        original.call(name, *args)
      end

      patient_says('Oi')

      expect(webhook_states).to eq([false])
      expect(execution.flow).to eq(flow)
      expect(execution.ai_enabled_before).to be(true)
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

    it 'ignores another trigger while in progress and logs it' do
      patient_says('Oi')
      run_flow_jobs
      Flows::StartService.new(flow: flow, conversation: conversation, started_by: :manual).perform

      expect(conversation.flow_executions.count).to eq(1)
      expect(execution.events.pluck(:kind)).to include('start_ignored')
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

    it 'is replaced by an automation "Iniciar fluxo"; ending the new flow turns the AI back on' do
      confirmation = published_flow(account: account, trigger: { type: 'manual' },
                                    nodes: [{ id: 'n_end', type: 'end', data: { message: 'Até logo' } }], edges: [%w[start out n_end]])
      parked = execution
      rule = create(:automation_rule, account: account, event_name: 'conversation_updated',
                                      actions: [{ action_name: 'start_flow', action_params: [confirmation.id] }])
      AutomationRules::ActionService.new(rule, account, conversation).perform

      expect(parked.reload).to have_attributes(ended_reason: 'replaced', replaced_by_id: execution.id)
      expect(conversation.reload.ai_enabled).to be(false)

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
end
