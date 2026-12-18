require 'rails_helper'

RSpec.describe Clinic::SearchIndexer do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:unit) { create(:clinic_unit, account: account, name: 'Centro', insurance_acceptance: 'listed') }
  let(:ana) { create(:professional, account: account, prefix: 'dra', name: 'Ana Souza', age_scope: 'all', integration_code: 'PRO-9') }
  let(:beto) { create(:professional, account: account, prefix: 'dr', name: 'Beto Lima') }
  let(:ana_link) { create(:professional_unit, professional: ana, clinic_unit: unit) }
  let(:beto_link) { create(:professional_unit, professional: beto, clinic_unit: unit) }
  let(:unimed) { create(:clinic_insurer, clinic_unit: unit, name: 'Unimed', integration_code: 'CONV-1') }
  let(:bradesco) { create(:clinic_insurer, clinic_unit: unit, name: 'Bradesco Saúde', plans_scope: 'listed') }
  let(:procedure) do
    create(:clinic_procedure, clinic_unit: unit, name: 'Consulta dermatológica', price_state: 'amount', base_price_cents: 25_000,
                              duration_minutes: 30, notes: 'Trazer exames anteriores', integration_code: 'PROC-7')
  end

  def entry(type, entity_id = nil)
    scope = ClinicSearchEntry.where(account: account, entity_type: type)
    scope = scope.where(entity_id: entity_id) if entity_id
    scope.sole
  end

  def index!
    described_class.new(account).perform
  end

  it 'writes the unit with its address, weekdays spelled out in order and policies, and no ids' do
    unit.update!(street: 'Rua A', number: '100', neighborhood: 'Centro', city: 'São Paulo', state: 'SP', zip_code: '01001000',
                 cancellation_policy_state: 'rules', cancellation_rules: ['Avisar com 24h'], late_tolerance_minutes: 15)
    unit.save_business_hours!([{ weekday: 0, active: false }, { weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' },
                               { weekday: 6, active: true, opens_at: '08:00', closes_at: '12:00' }])
    index!

    texto = entry('unidade').texto
    expect(texto).to include('Endereço: Rua A, 100 - Centro, São Paulo/SP, CEP 01001-000')
    expect(texto).to include("Horário de funcionamento:\n- Segunda: 08:00 às 18:00\n- Sábado: 08:00 às 12:00\n- Domingo: fechado")
    expect(texto).to include("Cancelamento:\n- Avisar com 24h", 'Tolerância de atraso: 15 minutos')
    expect(texto).not_to match(/\bnil\b|null|_id/)
    expect(entry('unidade').refs).to eq('clinic_unit_id' => unit.id)
  end

  it 'writes the professional per unit with the schedule and the insurers they take, with the exceptions (R9)' do
    create(:clinic_insurance_plan, clinic_insurer: unimed, name: 'Básico', excluded: true, exclusion_reason: 'rede restrita')
    sul = create(:clinic_insurer, clinic_unit: unit, name: 'SulAmérica')
    ana.update!(specialty_names: ['Dermatologia'])
    ana_link.replace_schedules!([{ weekday: 1, starts_at: '08:00', ends_at: '12:00' }, { weekday: 1, starts_at: '14:00', ends_at: '18:00' }])
    ana_link.replace_insurer_rules!([{ clinic_insurer_id: sul.id, excluded: true, exclusion_reason: 'não credenciada' }])
    index!

    professional = entry('profissional', ana.id)
    expect(professional.titulo).to eq('Dra. Ana Souza')
    expect(professional.texto).to include('Dra. Ana Souza, na unidade Centro', 'Especialidades: Dermatologia', 'Faixa etária: atende todas as idades')
    expect(professional.texto).to include("Horários na unidade Centro:\n- Segunda: 08:00 às 12:00, 14:00 às 18:00")
    expect(professional.texto).to include('- Unimed (todos os planos, exceto Básico (rede restrita))',
                                          'Não atende os convênios: SulAmérica (não credenciada)')
    expect(professional.texto).not_to include('PRO-9')
    expect(professional.refs).to include('professional_id' => ana.id, 'clinic_unit_id' => unit.id, 'integration_code' => 'PRO-9')
  end

  it 'writes the procedure with its notes, and one aggregated price entry with the coverage in steps (R6)' do
    ouro = create(:clinic_insurance_plan, clinic_insurer: bradesco, name: 'Ouro')
    create(:clinic_insurance_plan, clinic_insurer: bradesco, name: 'Prata')
    ana_link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 30_000)
    ana_link.prices.create!(clinic_procedure: procedure, clinic_insurer: unimed, price_state: 'covered')
    ana_link.prices.create!(clinic_procedure: procedure, clinic_insurer: bradesco, price_state: 'covered')
    ana_link.prices.create!(clinic_procedure: procedure, clinic_insurer: bradesco, clinic_insurance_plan: ouro, price_state: 'copay',
                            amount_cents: 3_000)
    beto_link.prices.create!(clinic_procedure: procedure, clinic_insurer: unimed, price_state: 'covered')
    index!

    expect(entry('procedimento').texto).to include('Observações: Trazer exames anteriores', 'Duração: 30 minutos',
                                                   'Realizado por: Dra. Ana Souza, Dr. Beto Lima')
    price = entry('ppcp_preco')
    expect(price.titulo).to eq('Preço: Consulta dermatológica')
    expect(price.texto).to eq(<<~TEXT.strip)
      Preço de Consulta dermatológica, na unidade Centro
      Realizado por: Dra. Ana Souza, Dr. Beto Lima
      Particular: com Dra. Ana Souza: R$ 300,00; com Dr. Beto Lima: R$ 250,00
      Convênios:
      - Bradesco Saúde (somente os planos Ouro e Prata): com Dra. Ana Souza: coberto pelo convênio, sem custo para o paciente; com Dr. Beto Lima: não coberto; plano Ouro: com Dra. Ana Souza: coparticipação de R$ 30,00; com Dr. Beto Lima: não coberto
      - Unimed (todos os planos): coberto pelo convênio, sem custo para o paciente
    TEXT
    expect(price.refs).to include('procedure_id' => procedure.id, 'integration_code' => 'PROC-7')
    expect(ClinicSearchEntry.where(account: account).pluck(:entity_type)).not_to include('plano')
  end

  it 'writes the insurer with the plans it takes and who takes it, and the specialty with its professionals' do
    create(:clinic_insurance_plan, clinic_insurer: unimed, name: 'Básico', excluded: true, exclusion_reason: 'rede restrita')
    ana_link
    beto_link.replace_insurer_rules!([{ clinic_insurer_id: unimed.id, excluded: true, exclusion_reason: 'descredenciado' }])
    ana.update!(specialty_names: ['Dermatologia'])
    index!

    expect(entry('convenio').texto).to include('Planos aceitos: todos os planos, exceto Básico (rede restrita)',
                                               'Profissionais que atendem: Dra. Ana Souza',
                                               'Profissionais que não atendem: Dr. Beto Lima (descredenciado)')
    expect(entry('especialidade').texto).to eq("Especialidade: Dermatologia\nProfissionais: Dra. Ana Souza (Centro)")
  end

  it 'gives the inactive their own text and drops what was deleted' do
    procedure
    ana_link
    index!
    expect(ClinicSearchEntry.where(account: account, entity_type: 'ppcp_preco')).to exist

    ana.update!(active: false)
    procedure.update!(active: false)
    index!

    expect(entry('profissional', ana.id).texto).to eq('Dra. Ana Souza não atende mais na clínica.')
    expect(entry('procedimento').texto).to eq('A unidade Centro não realiza mais o procedimento Consulta dermatológica.')
    expect(ClinicSearchEntry.where(account: account, entity_type: 'ppcp_preco')).not_to exist

    unimed.destroy!
    expect { index! }.not_to(change { ClinicSearchEntry.where(entity_type: 'convenio').count })
    procedure.destroy!
    index!
    expect(ClinicSearchEntry.where(account: account, entity_type: 'procedimento')).not_to exist
  end

  it 'keeps the embedding of an unchanged text, drops it when the text changes and queues the pending ones' do
    procedure
    index!
    record = entry('procedimento')
    record.update!(embedding: Array.new(1536, 0.1), embedded_digest: record.content_digest)

    expect { index! }.not_to(change { record.reload.updated_at })
    expect(record.reload.embedding).to be_present

    procedure.update!(description: 'Avaliação da pele')
    expect { index! }.to have_enqueued_job(Clinic::EmbedSearchEntryJob)
    expect(ClinicSearchEntry.pending_embedding).to include(record)
  end
end
