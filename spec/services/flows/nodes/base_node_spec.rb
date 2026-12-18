require 'rails_helper'

RSpec.describe Flows::Nodes::BaseNode do
  let(:account) { create(:account, locale: 'en', ai_status_uses_attribute: true) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:contact) { create(:contact, account: account, name: 'Maria') }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox) }

  before { enable_flow_builder(account) }

  after { Current.reset }

  def start(nodes, edges, settings: {})
    flow = published_flow(account: account, nodes: nodes, edges: edges, trigger: { type: 'manual' }, settings: settings)
    Flows::StartService.new(flow: flow, conversation: conversation, started_by: :manual).perform
    run_flow_jobs
    flow
  end

  def patient_says(content)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, message_type: :incoming, content: content)
    run_flow_jobs
  end

  def execution = conversation.flow_executions.order(:id).last
  def sent = conversation.messages.outgoing.where(private: false).order(:id).select(&:sent_by_flow?)

  it 'Mensagem: sends balloons in order with variables and keeps a reply sent during the pause' do
    start([{ id: 'm', type: 'message', data: { messages: [{ id: '1', kind: 'text', content: 'Oi {{contact.first_name}}' },
                                                          { id: '2', kind: 'text', content: 'Segundo', delay_seconds: 5 }] } },
           { id: 'q', type: 'question', data: { content: 'Seu nome completo?', target: { type: 'contact_name' }, validation: 'full_name' } },
           { id: 'e', type: 'end' }],
          [%w[start out m], %w[m out q], %w[q answered e], %w[q invalid e]])

    expect(sent.map(&:content)).to eq(['Oi Maria', 'Segundo', 'Seu nome completo?'])
  end

  it 'Pergunta: refuses an invalid answer, then stores a valid one in the custom attribute' do
    create(:custom_attribute_definition, account: account, attribute_key: 'cpf', attribute_model: 'contact_attribute', attribute_display_type: 'text')
    start([{ id: 'q', type: 'question', data: { content: 'CPF?', target: { type: 'contact_attribute', key: 'cpf' }, validation: 'cpf' } },
           { id: 'e', type: 'end', data: { message: 'Obrigado' } }],
          [%w[start out q], %w[q answered e], %w[q invalid e]], settings: { invalid_reply_message: 'Não entendi' })

    patient_says('123')
    expect(sent.last(2).map(&:content)).to eq(['Não entendi', 'CPF?'])

    patient_says('529.982.247-25')
    expect(contact.reload.custom_attributes['cpf']).to eq('52998224725')
    expect(execution.ended_reason).to eq('closed')
  end

  it 'Menu: native buttons on the site widget, saved choice on the conversation' do
    widget_inbox = create(:inbox, account: account)
    conversation.update!(inbox: widget_inbox)
    start([{ id: 'm', type: 'menu', data: { content: 'Escolha', options: [{ id: 'a', title: 'Agendar' }, { id: 'b', title: 'Valores' }],
                                            save_to: { type: 'conversation_attribute', key: 'interesse' } } },
           { id: 'e', type: 'end' }],
          [%w[start out m], %w[m opt_a e], %w[m opt_b e], %w[m invalid e]])

    menu = sent.last
    expect(menu.content_type).to eq('input_select')
    expect(menu.content_attributes['items'].pluck('title')).to eq(%w[Agendar Valores])

    patient_says('Valores')
    expect(conversation.reload.custom_attributes['interesse']).to eq('Valores')
  end

  it 'Template: on a QR code inbox sends the text with numbered buttons and follows the tapped one' do
    start([{ id: 't', type: 'template', data: { template_name: 'lembrete_24h', body_text: 'Olá {{nome}}', params: { nome: '{{contact.first_name}}' },
                                                buttons: [{ id: 'c', title: 'Confirmar' }, { id: 'r', title: 'Remarcar' }] } },
           { id: 'ok', type: 'end', data: { message: 'Confirmado' } }, { id: 'no', type: 'end', data: { message: 'Vamos remarcar' } }],
          [%w[start out t], %w[t opt_c ok], %w[t opt_r no], %w[t invalid no]])

    expect(sent.last.content).to eq("Olá Maria\n\n1 - Confirmar\n2 - Remarcar")
    patient_says('2')
    expect(sent.last.content).to eq('Vamos remarcar')
  end

  it 'Condição and Ação no CRM: follows the matching branch and names the flow in the activities' do
    account.update!(funnel_enabled: true)
    stage = create(:funnel_stage)
    rule = { attribute_type: 'contact', attribute_key: 'name', operator: 'equal_to', values: ['maria'] }
    flow = start([{ id: 'c', type: 'condition', data: { branches: [{ id: 'vip', name: 'VIP', rules: [rule] }] } },
                  { id: 'crm', type: 'crm_action', data: { actions: [{ action_name: 'add_label', action_params: ['vip'] },
                                                                     { action_name: 'move_to_funnel_stage', action_params: [stage.id] },
                                                                     { action_name: 'add_private_note',
                                                                       action_params: ['Nota {{contact.name}}'] }] } },
                  { id: 'e', type: 'end' }],
                 [%w[start out c], %w[c branch_vip crm], %w[c else e], %w[crm out e]])

    expect(conversation.reload.label_list).to include('vip')
    expect(conversation.funnel_stage_id).to eq(stage.id)
    expect(conversation.messages.where(private: true).last.content).to eq('Nota Maria')
    expect(execution.events.pluck(:kind)).to include('crm_action', 'branch_taken')
    expect(I18n.t('flows.system_name', name: flow.name)).to include(flow.name)
  end

  it 'Ação "Enviar mensagem privada": mentions notify the agents and team members, a removed agent is skipped' do
    agent = create(:user, account: account, role: :agent, name: 'Ana')
    member = create(:user, account: account, role: :agent, name: 'Bia')
    removed = create(:user, account: account, role: :agent, name: 'Caio')
    create(:inbox_member, inbox: inbox, user: agent)
    create(:inbox_member, inbox: inbox, user: member)
    team = create(:team, account: account, name: 'Comercial')
    create(:team_member, team: team, user: member)
    removed.account_users.destroy_all
    text = "[@Ana](mention://user/#{agent.id}/Ana) [@Comercial](mention://team/#{team.id}/Comercial) " \
           "[@Caio](mention://user/#{removed.id}/Caio) pode assumir?"

    start([{ id: 'crm', type: 'crm_action', data: { actions: [{ action_name: 'add_private_note', action_params: [text] }] } },
           { id: 'e', type: 'end', data: { message: 'Fim' } }],
          [%w[start out crm], %w[crm out e]])

    note = conversation.messages.where(private: true).last
    expect(note.content).to eq(text)
    expect(note.sender).to be_nil
    expect(sent.last.content).to eq('Fim')

    perform_enqueued_jobs { Messages::MentionService.new(message: note).perform }
    expect(Notification.where(notification_type: 'conversation_mention', primary_actor: conversation).pluck(:user_id))
      .to contain_exactly(agent.id, member.id)
    expect(conversation.mentions.pluck(:user_id)).to contain_exactly(agent.id, member.id)
  end

  it 'Tabela de horários: picks the range in the inbox timezone, else the default' do
    inbox.update!(timezone: 'America/Sao_Paulo')
    tuesday_evening = Time.find_zone('America/Sao_Paulo').local(2026, 12, 1, 19, 0)
    travel_to(tuesday_evening) do
      range = { id: 'wk', name: 'Seg–Sex', days: [1, 2, 3, 4, 5], from: '08:00', to: '18:00' }
      start([{ id: 's', type: 'schedule', data: { mode: 'ranges', ranges: [range] } },
             { id: 'in', type: 'end', data: { message: 'Aberto' } }, { id: 'out', type: 'end', data: { message: 'Fechado' } }],
            [%w[start out s], %w[s range_wk in], %w[s default out]])
    end

    expect(sent.last.content).to eq('Fechado')
  end

  it 'Espera: resumes after the time and follows "Paciente respondeu" on a reply' do
    start([{ id: 'w', type: 'wait', data: { mode: 'duration', amount: 2, unit: 'hours' } },
           { id: 'later', type: 'end', data: { message: 'Passou' } }, { id: 'reply', type: 'end', data: { message: 'Respondeu' } }],
          [%w[start out w], %w[w timeout later], %w[w replied reply]])

    expect(execution).to have_attributes(waiting_for: 'time')
    expect(execution.due_at).to be_within(1.minute).of(2.hours.from_now)
    patient_says('oi')
    expect(sent.last.content).to eq('Respondeu')
  end

  it 'Webhook: 2xx follows success and stores the response path; failures follow failure' do
    create(:custom_attribute_definition, account: account, attribute_key: 'paciente_id', attribute_model: 'contact_attribute')
    response = instance_double(Net::HTTPOK, code: '200', body: { paciente: { id: 42 } }.to_json)
    allow(SsrfFilter).to receive(:post).and_return(response)
    start([{ id: 'h', type: 'webhook', data: { method: 'POST', url: 'https://api.clinica.com/pacientes', body: '{"nome":"{{contact.name}}"}',
                                               save: [{ id: 's', path: 'paciente.id', target: 'contact', key: 'paciente_id' }] } },
           { id: 'ok', type: 'end', data: { message: 'ok' } }, { id: 'ko', type: 'end', data: { message: 'falhou' } }],
          [%w[start out h], %w[h success ok], %w[h failure ko]])

    expect(SsrfFilter).to have_received(:post).with('https://api.clinica.com/pacientes', hash_including(body: '{"nome":"Maria"}'))
    expect(contact.reload.custom_attributes['paciente_id']).to eq(42)
    expect(sent.last.content).to eq('ok')
    expect(execution.events.find_by(kind: 'http_request').data).to include('status' => 200, 'url' => 'https://api.clinica.com/pacientes')
  end

  it 'Encerrar with "Resolver a conversa" resolves and brings the AI back' do
    start([{ id: 'e', type: 'end', data: { message: 'Tchau', resolve: true } }], [%w[start out e]])

    expect(conversation.reload).to be_resolved
    expect(conversation.ai_enabled).to be(true)
  end

  it 'stop words run the stop action in any block waiting for a reply' do
    team = create(:team, account: account)
    start([{ id: 'q', type: 'question', data: { content: 'Nome?', target: { type: 'contact_name' } } }, { id: 'e', type: 'end' }],
          [%w[start out q], %w[q answered e], %w[q invalid e]],
          settings: { stop_keywords: ['atendente'], stop_action: { type: 'transfer', team_id: team.id } })

    patient_says('quero um atendente')
    expect(execution.reload.ended_reason).to eq('handed_to_team')
    expect(conversation.reload.team).to eq(team)
  end
end
