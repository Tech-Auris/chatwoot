require 'rails_helper'

RSpec.describe Clinic::ContextSerializer do
  subject(:context) { described_class.new(account).as_json }

  let(:account) { create(:account, name: 'Clínica Sol', internal_onboarding_migrated: true) }
  let(:unit) do
    create(:clinic_unit, account: account, name: 'Centro', street: 'Rua A', number: '10', city: 'São Paulo', state: 'SP',
                         phones: [{ 'sector' => 'Recepção', 'number' => '11999990000', 'responsible' => '' }],
                         infrastructure: { 'wifi' => true }, rescheduling_policy_state: 'rules', rescheduling_rules: ['Até 24h antes'],
                         cancellation_policy_state: 'none', required_booking_fields: %w[full_name cpf], insurance_acceptance: 'listed')
  end
  let(:insurer) { create(:clinic_insurer, clinic_unit: unit, name: 'Unimed', plans_scope: 'all') }
  let(:procedure) do
    create(:clinic_procedure, clinic_unit: unit, name: 'Consulta', duration_minutes: 30, price_state: 'amount', base_price_cents: 30_000,
                              notes: 'Trazer exames anteriores')
  end
  let(:professional) { create(:professional, account: account, prefix: 'dra', name: 'Ana Souza', age_scope: 'all', integration_code: '77') }
  let(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }

  before do
    create(:account_ai_profile, account: account, objective: nil)
    unit.save_business_hours!([
                                { weekday: 6, active: true, opens_at: '08:00', closes_at: '12:00' },
                                { weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' },
                                { weekday: 2, active: true, opens_at: '08:00', closes_at: '18:00' },
                                { weekday: 3, active: true, opens_at: '08:00', closes_at: '18:00' },
                                { weekday: 0, active: false }
                              ])
    unit.private_payment_methods.create!(payment_method: 'pix', notes: 'chave CNPJ')
    professional.update!(specialty_names: ['Dermatologia'])
    link.replace_schedules!([{ weekday: 4, starts_at: '14:00', ends_at: '18:00' }, { weekday: 2, starts_at: '08:00', ends_at: '12:00' }])
    link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 25_000)
    link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'covered')
  end

  it 'keeps the cache keys, without the dead convenio and plano ones' do
    expect(context.keys).to eq(%i[clinica unidade unidade_horario unidade_convenio unidade_plano profissional profissional_agenda procedimento
                                  ppcp especialidade profissional_especialidade ferramenta clinica_ferramenta])
  end

  it 'brings the assistant without blank fields' do
    expect(context[:clinica]).to eq([{ nome: 'Clínica Sol', nome_assistente: 'Clara', funcao_assistente: 'secretária', idiomas: ['pt-BR'] }])
  end

  it 'brings the unit with its states, labels and compact business hours' do
    expect(context[:unidade].first).to include(
      nome: 'Centro', telefones: [{ setor: 'Recepção', numero: '11999990000' }], infraestrutura: ['Wi-Fi'],
      horario_resumo: 'segunda a quarta, 8h às 18h; sábado, 8h às 12h', nao_realiza_estado: 'unset',
      politica_agendamento_reagendamento_estado: 'rules', politica_agendamento_reagendamento: ['Até 24h antes'],
      politica_agendamento_cancelamento_estado: 'none', dados_obrigatorios: ['Nome completo', 'CPF'], aceita_convenios: 'listed',
      formas_pagamento_particular: ['PIX: chave CNPJ']
    )
    expect(context[:unidade].first).not_to have_key(:politica_agendamento_cancelamento)
  end

  it 'spells out the weekdays, ordered Sunday to Saturday, and leaves closed days out' do
    expect(context[:unidade_horario].map { |hour| hour.values_at(:dia_semana, :dia_semana_nome, :abre, :fecha) }).to eq(
      [[1, 'Segunda', '08:00', '18:00'], [2, 'Terça', '08:00', '18:00'], [3, 'Quarta', '08:00', '18:00'], [6, 'Sábado', '08:00', '12:00']]
    )
    expect(context[:profissional_agenda].map { |item| item[:dia_semana_nome] }).to eq(%w[Terça Quinta])
  end

  it 'brings each professional per unit with the age state and the integration code' do
    expect(context[:profissional]).to eq([{ id: link.id, unidade_id: unit.id, nome: 'Dra. Ana Souza', faixa_etaria: 'all', integration_data: '77' }])
    expect(context[:profissional_especialidade]).to eq([{ profissional_id: link.id, especialidade_id: professional.specialties.first.id }])
    expect(context[:especialidade].map { |specialty| specialty[:nome] }).to eq(['Dermatologia'])
  end

  it 'brings prices as states, with the notes of the procedure' do
    expect(context[:procedimento].first).to include(nome: 'Consulta', preco: 'amount', valor: 300.0, observacoes: 'Trazer exames anteriores',
                                                    agendavel: true)
    expect(context[:ppcp]).to contain_exactly(
      { profissional_id: link.id, unidade_id: unit.id, procedimento_id: procedure.id, preco: 'amount', valor_procedimento: 250.0 },
      { profissional_id: link.id, unidade_id: unit.id, procedimento_id: procedure.id, convenio_id: insurer.id, preco: 'covered' }
    )
  end

  it 'leaves inactive records out' do
    create(:clinic_unit, account: account, active: false)
    professional.update!(active: false)
    insurer.update!(active: false)
    create(:clinic_procedure, clinic_unit: unit, active: false)

    expect(context[:unidade].size).to eq(1)
    expect(context.values_at(:profissional, :profissional_agenda, :ppcp, :especialidade, :unidade_convenio)).to all(be_empty)
    expect(context[:procedimento].size).to eq(1)
  end

  it 'has no null or blank value anywhere' do
    values = ->(item) { item.is_a?(Hash) ? item.values.flat_map(&values) : [item] }
    leaves = context.values.flatten.flat_map(&values)

    expect(leaves).not_to include(nil, '', [], {})
  end
end
