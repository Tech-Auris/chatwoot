require 'rails_helper'

RSpec.describe VirtualClinic::Persona do
  let(:account) { create(:account, name: 'Clínica Sorriso') }
  let(:user) { create(:user, account: account, name: 'Paula') }

  it 'gives each persona its name, model and tool allowlist' do
    secretary = described_class.find!('secretary')
    manager = described_class.find!('manager')

    expect([secretary.name, manager.name]).to eq(%w[Clara Helena])
    expect([secretary.model, manager.model]).to eq(%w[gpt-4.1-mini gpt-5.1])
    expect(secretary.tools).to include('follow_ups_em_andamento')
    expect(secretary.tools).not_to include('funil_resumo', 'conversao_por_campanha')
    expect(manager.tools).to include('agendamentos_resumo', 'horarios_pico', 'conversao_por_campanha')
  end

  it 'has Luciano for marketing, with the marketing tools Clara does not have' do
    marketing = described_class.find!('marketing')

    expect([marketing.name, marketing.model]).to eq(%w[Luciano gpt-5.1])
    expect(marketing.tools).to include('analytics_marketing', 'campanhas_whatsapp', 'templates_meta', 'conversoes_pixel', 'publicos')
    expect(described_class.find!('secretary').tools)
      .not_to include('resumo_periodo', 'analytics_marketing', 'conversao_por_campanha', 'campanhas_whatsapp', 'publicos')
  end

  it 'keeps every teammate on until the clinic turns one off, and Clara always on' do
    expect(described_class.all(account: account).map(&:enabled?)).to eq([true, true, true])

    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'marketing' => { 'enabled' => false }, 'secretary' => { 'enabled' => false } } })
                       .save!(validate: false)

    expect(described_class.all(account: account.reload).to_h { |persona| [persona.key, persona.enabled?] })
      .to eq('secretary' => true, 'manager' => true, 'marketing' => false)
    expect(described_class.all.map(&:can_disable?)).to eq([false, true, true])
  end

  it 'lets Helena and Luciano ask each other, and nobody else' do
    expect(described_class.find!('manager').teammates.map(&:key)).to eq(%w[secretary marketing])
    expect(described_class.find!('marketing').teammates.map(&:key)).to eq(%w[manager])
    expect(described_class.find!('secretary').teammates).to be_empty
  end

  it 'sends marketing questions from Clara to Luciano' do
    prompt = described_class.find!('secretary').instructions(account: account, user: user)

    expect(prompt).to include('isso é com o Luciano, do marketing')
  end

  it 'renders the prompt with the clinic, the user and the date' do
    prompt = described_class.find!('manager').instructions(account: account, user: user)

    expect(prompt).to include('Você é Helena, a gerente da Clínica Sorriso', 'conversando com Paula')
    expect(prompt).to include('Esse dado ainda não está na Auris.')
    expect(prompt).to include(Time.current.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y'))
  end

  it 'keeps the evaluation questions in tools each persona has' do
    described_class.all.each do |persona|
      questions = YAML.load_file(Rails.root.join("config/virtual_clinic/eval/#{persona.key}.yml"))
      expect(questions.flat_map { |item| item['tools'] } - persona.tools).to be_empty
    end
  end

  it 'takes the names the clinic gave the team in the editor' do
    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'manager' => { 'name' => 'Marta' } } }).save!(validate: false)

    expect(described_class.all(account: account).map(&:name)).to eq(%w[Clara Marta Luciano])
    expect(described_class.find!('secretary', account: account).instructions(account: account, user: user))
      .to include('a Marta, a gerente, responde isso melhor')
  end

  it 'tells the page which tools each persona uses and who it can ask' do
    json = described_class.find!('manager').as_json

    expect(json).to include(persona: 'manager', name: 'Helena', delegates_to: %w[secretary marketing])
    expect(json[:tools]).to include('funil_resumo', 'horarios_pico')
    expect(described_class.find!('secretary').as_json).to include(delegates_to: [], tools: include('atendimento_agora'))
  end

  it 'refuses an unknown persona' do
    expect { described_class.find!('financeiro') }.to raise_error(ActiveRecord::RecordNotFound)
  end

  describe 'reading the agents from the database' do
    it 'answers the same as the YAML once the account has its rows' do
      snapshot = lambda do
        described_class.all(account: account.reload).map do |persona|
          [persona.as_json, persona.model, persona.instructions(account: account, user: user)]
        end
      end
      before = snapshot.call

      VirtualClinic::AgentProvisioner.ensure!(account)

      expect(snapshot.call).to eq(before)
    end

    it 'uses what the row says over the YAML' do
      VirtualClinic::AgentProvisioner.ensure!(account)
      account.virtual_clinic_agents.find_by(key: 'manager').update!(name: 'Marta', suggestions: ['Como foi a semana?'], model: 'gpt-4.1')

      persona = described_class.find!('manager', account: account.reload)

      expect([persona.name, persona.suggestions, persona.model]).to eq(['Marta', ['Como foi a semana?'], 'gpt-4.1'])
    end

    it 'keeps old conversations and alerts opening after the migration' do
      thread = VirtualClinicThread.create!(account: account, user: user, persona: 'manager')
      alert = account.virtual_clinic_alerts.create!(persona: 'secretary', rule: 'waiting_patients', payload: { count: 2, minutes: 30 })

      VirtualClinic::AgentProvisioner.ensure!(account)

      expect(described_class.find!(thread.reload.persona, account: account.reload).name).to eq('Helena')
      expect(described_class.find!(alert.reload.persona, account: account).name).to eq('Clara')
    end
  end

  it 'lets Clara hand a question to an agent the clinic created, on Padrão only' do
    create(:virtual_clinic_agent, account: account, key: 'financeiro_ab12')

    expect(described_class.find!('secretary', account: account).teammates).to be_empty
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
    expect(described_class.find!('secretary', account: account).teammates.map(&:key)).to eq(['financeiro_ab12'])
    expect(described_class.find!('financeiro_ab12', account: account).teammates.map(&:key)).to eq(%w[secretary manager marketing])
  end
end
