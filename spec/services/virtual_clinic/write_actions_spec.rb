require 'rails_helper'

RSpec.describe VirtualClinic::WriteActions do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:account_user) { account.account_users.find_by(user: admin) }
  let(:later) { 2.days.from_now.change(sec: 0).iso8601 }

  def action_for(key, **params)
    described_class.build(key, account, { 'conversa' => conversation.display_id }.merge(params.stringify_keys))
  end

  it 'lists the five write actions' do
    expect(described_class.keys).to eq(%w[agendar_mensagem criar_follow_up adicionar_etiqueta mover_no_funil transferir_conversa])
  end

  it 'schedules a message as the approver' do
    action = action_for('agendar_mensagem', texto: 'Lembrete da consulta', quando: later)

    expect(action.problem).to be_nil
    expect(action.allowed?(account_user)).to be(true)
    scheduled = action.execute!(admin)
    expect(scheduled).to have_attributes(content: 'Lembrete da consulta', author: admin, status: 'pending', hold_on_reply: false)
  end

  it 'makes a follow-up that holds when the patient replies' do
    expect(action_for('criar_follow_up', texto: 'Tudo bem?', quando: later).execute!(admin).hold_on_reply).to be(true)
  end

  it 'refuses a message in the past or a conversation of another account' do
    expect(action_for('agendar_mensagem', texto: 'Oi', quando: 1.day.ago.iso8601).problem).to be_present
    other = create(:conversation)
    action = described_class.build('agendar_mensagem', account, 'conversa' => other.display_id + 1000, 'texto' => 'Oi', 'quando' => later)
    expect(action.problem).to be_present
  end

  it 'adds an existing label only' do
    create(:label, account: account, title: 'retorno')

    expect(action_for('adicionar_etiqueta', etiqueta: 'inexistente').problem).to be_present
    action_for('adicionar_etiqueta', etiqueta: 'Retorno').execute!(admin)
    expect(conversation.reload.label_list).to eq(['retorno'])
  end

  it 'transfers the conversation to a person of the account' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, user: agent, inbox: conversation.inbox)

    expect(action_for('transferir_conversa', agente_id: create(:user).id).problem).to be_present
    action_for('transferir_conversa', agente_id: agent.id).execute!(admin)
    expect(conversation.reload.assignee).to eq(agent)
  end

  it 'moves the conversation in the funnel, with the funnel module' do
    stage = create(:funnel_stage)
    action = action_for('mover_no_funil', etapa_id: stage.id)

    expect(action.problem).to be_nil
    action.execute!(admin)
    expect(conversation.reload.funnel_stage).to eq(stage)
  end

  it 'only lets someone who sees the conversation approve' do
    agent = create(:user, account: account, role: :agent)
    action = action_for('adicionar_etiqueta', etiqueta: 'retorno')

    expect(action.allowed?(account.account_users.find_by(user: agent))).to be(false)
  end
end
