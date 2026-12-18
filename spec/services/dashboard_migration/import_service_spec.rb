require 'rails_helper'

RSpec.describe DashboardMigration::ImportService do
  let(:account) { create(:account) }
  let(:apply) { true }
  let(:ids) { Hash.new { |hash, key| hash[key] = SecureRandom.uuid } }
  let(:data) do
    DashboardMigration::Source.normalize(
      'clinica' => [{ 'id' => ids[:clinica], 'nome' => 'Clínica Sol', 'nome_assistente' => 'Clara', 'funcao_assistente' => 'secretária',
                      'restricoes' => "NUNCA dar diagnóstico\nSEMPRE confirmar o nome", 'idiomas' => %w[pt-BR en], 'estilo_escrita' => 'Cordial' }],
      'ferramenta' => [{ 'id' => ids[:ferramenta], 'nome' => 'Agendamento', 'interno_texto_prompt' => 'Use para agendar',
                         'frase_ausencia' => 'Não agendamos' }],
      'clinica_ferramenta' => [{ 'id' => SecureRandom.uuid, 'ferramenta_id' => ids[:ferramenta], 'ativo' => true,
                                 'interno_texto_prompt' => 'Só manhãs' }],
      'unidade' => [{
        'id' => ids[:unidade], 'nome' => 'Centro', 'cep' => '01310-100', 'estado' => 'sp',
        'telefones' => [{ 'setor' => 'Recepção', 'numero' => '1133334444' }],
        'infraestrutura' => ['Estacionamento gratuito', 'Lanchonete'], 'diferenciais' => ['20 anos de tradição'],
        'politica_agendamento_cancelamento' => ['Avisar com 24h'], 'politica_tolerancia_atraso_minutos' => 7,
        'formas_pagamento_particular' => ['PIX', 'Cartão parcelado', 'Cheque'], 'ativo' => true
      }],
      'unidade_horario' => [
        { 'unidade_id' => ids[:unidade], 'dia_semana' => 1, 'abre' => '08:00:00', 'fecha' => '12:00:00', 'ativo' => true },
        { 'unidade_id' => ids[:unidade], 'dia_semana' => 1, 'abre' => '14:00:00', 'fecha' => '18:00:00', 'ativo' => true }
      ],
      'unidade_convenio' => [
        { 'id' => ids[:unimed], 'unidade_id' => ids[:unidade], 'nome' => 'Unimed', 'observacoes' => 'Todos, exceto o Essencial', 'ativo' => true },
        { 'id' => ids[:particular], 'unidade_id' => ids[:unidade], 'nome' => 'Particular', 'ativo' => true }
      ],
      'unidade_plano' => [
        { 'id' => ids[:todos], 'unidade_convenio_id' => ids[:unimed], 'nome' => 'Todos os planos Unimed', 'ativo' => true },
        { 'id' => ids[:plano_a], 'unidade_convenio_id' => ids[:unimed], 'nome' => 'Plano A', 'ativo' => true }
      ],
      'categoria' => [{ 'id' => ids[:categoria], 'nome' => 'Consultas' }],
      'procedimento_categoria' => [{ 'id' => ids[:proc_cat], 'unidade_id' => ids[:unidade], 'nome' => 'Consultas',
                                     'categoria_id' => ids[:categoria] }],
      'procedimento' => [
        { 'id' => ids[:consulta], 'unidade_id' => ids[:unidade], 'nome' => 'Consulta', 'valor' => 350, 'duracao_em_minutos' => 30,
          'procedimento_categoria_id' => ids[:proc_cat], 'ativo' => true },
        { 'id' => ids[:exame], 'unidade_id' => ids[:unidade], 'nome' => 'Exame', 'valor' => 9_999_999.99, 'codigo_tuss' => '1.01.01.01-2',
          'ativo' => true }
      ],
      'profissional' => [
        { 'id' => ids[:prof], 'unidade_id' => ids[:unidade], 'nome' => 'Dra. Ana Souza', 'graduacao' => ['Medicina USP - CRM 123456 SP'],
          'ativo' => true,
          'integration_data' => '77' }
      ],
      'profissional_agenda' => [{ 'profissional_id' => ids[:prof], 'dia_semana' => 2, 'inicio' => '09:00:00', 'fim' => '12:00:00', 'ativo' => true }],
      'especialidade' => [{ 'id' => ids[:esp], 'nome' => 'Dermatologia' }],
      'profissional_especialidade' => [{ 'profissional_id' => ids[:prof], 'especialidade_id' => ids[:esp] }],
      'profissional_unidade_convenio' => [{ 'profissional_id' => ids[:prof], 'unidade_convenio_id' => ids[:unimed], 'ativo' => true }],
      'ppcp' => [
        { 'id' => SecureRandom.uuid, 'unidade_id' => ids[:unidade], 'profissional_id' => ids[:prof], 'procedimento_id' => ids[:consulta],
          'convenio_id' => ids[:unimed], 'plano_id' => ids[:todos], 'valor_procedimento' => 0, 'ativo' => true },
        { 'id' => SecureRandom.uuid, 'unidade_id' => ids[:unidade], 'profissional_id' => ids[:prof], 'procedimento_id' => ids[:consulta],
          'convenio_id' => ids[:unimed], 'plano_id' => ids[:plano_a], 'valor_procedimento' => 0, 'ativo' => true },
        { 'id' => SecureRandom.uuid, 'unidade_id' => ids[:unidade], 'profissional_id' => ids[:prof], 'procedimento_id' => ids[:consulta],
          'convenio_id' => ids[:particular], 'valor_procedimento' => 400, 'ativo' => true },
        { 'id' => SecureRandom.uuid, 'unidade_id' => ids[:unidade], 'profissional_id' => nil, 'procedimento_id' => ids[:consulta],
          'convenio_id' => ids[:particular], 'valor_procedimento' => 300, 'ativo' => true }
      ]
    )
  end
  let!(:consultations) { create(:procedure_category_kind, key: 'consultations', name: 'Consultas') }

  before { create(:procedure_category_kind, key: 'custom', name: 'Personalizada') }

  def import(apply: true)
    described_class.new(account: account, data: data, apply: apply).perform
  end

  it 'imports the AI assistant and the tools' do
    import
    profile = account.reload.account_ai_profile

    expect(profile).to have_attributes(assistant_name: 'Clara', writing_style: 'Cordial', languages: %w[pt-BR en],
                                       restrictions: ['NUNCA dar diagnóstico', 'SEMPRE confirmar o nome'])
    expect(account.account_ai_tools.sole).to have_attributes(prompt_override: 'Só manhãs', enabled: true)
    expect(AiTool.find_by!(key: 'agendamento')).to have_attributes(default_prompt: 'Use para agendar', absence_phrase: 'Não agendamos')
  end

  it 'imports the unit with policies, hours, differentials and private payment' do
    report = import
    unit = account.clinic_units.sole

    expect(unit).to have_attributes(legacy_id: ids[:unidade], zip_code: '01310100', state: 'SP', cancellation_policy_state: 'rules',
                                    rescheduling_policy_state: 'unset', infrastructure: { 'free_parking' => true }, insurance_acceptance: 'listed',
                                    other_facilities: [{ 'name' => 'Lanchonete', 'description' => '' }])
    expect(unit.phones).to eq([{ 'sector' => 'Recepção', 'number' => '1133334444', 'responsible' => '' }])
    expect(unit.late_tolerance_minutes).to be_nil
    expect(unit.differentials.pluck(:category, :text)).to eq([['other', '20 anos de tradição']])
    expect(unit.private_payment_methods.pluck(:payment_method)).to contain_exactly('pix', 'card_installments')
    expect(unit.business_hours.sole).to have_attributes(weekday: 1, note: '08:00–12:00, 14:00–18:00',
                                                        closes_at: Time.zone.parse('2000-01-01 18:00').utc)
    expect(report.review).to include(a_string_matching(/Cheque/), a_string_matching(/late_tolerance_minutes/))
  end

  it 'turns "Todos os planos" into every plan and keeps free-text exceptions for review' do
    report = import
    insurer = ClinicInsurer.sole

    expect(insurer).to have_attributes(name: 'Unimed', plans_scope: 'all', notes: 'Todos, exceto o Essencial')
    expect(insurer.plans.pluck(:name)).to eq(['Plano A'])
    expect(report.review).to include(a_string_matching(/Unimed: observação/))
  end

  it 'converts the procedure prices and keeps the category' do
    import
    consulta, exame = ClinicProcedure.order(:name).to_a

    expect(consulta).to have_attributes(price_state: 'amount', base_price_cents: 35_000, category: ClinicProcedureCategory.sole)
    expect(ClinicProcedureCategory.sole).to have_attributes(name: nil, kind: consultations)
    expect(exame).to have_attributes(price_state: 'on_request', tuss_code: '10101012')
  end

  it 'imports the professional with council, specialties, schedule, insurers and collapsed prices' do
    report = import
    professional = account.professionals.sole
    link = professional.professional_units.sole

    expect(professional).to have_attributes(prefix: 'dra', name: 'Ana Souza', council: 'CRM', council_number: '123456', council_uf: 'SP',
                                            integration_code: '77', age_scope: 'unset')
    expect(professional.specialties.pluck(:name)).to eq(['Dermatologia'])
    expect(link).to have_attributes(insurers_scope: 'listed')
    expect(link.insurer_rules.sole.clinic_insurer.name).to eq('Unimed')
    expect(link.schedules.sole).to have_attributes(weekday: 2)
    expect(link.prices.map { |price| [price.clinic_insurer&.name, price.clinic_insurance_plan_id, price.price_state, price.amount_cents] })
      .to contain_exactly(['Unimed', nil, 'covered', nil], [nil, nil, 'amount', 40_000])
    expect(report.review).to include('1 linhas de preço (PPCP) sem profissional ficaram de fora')
  end

  it 'joins the rows of the same person in several units into one profile' do
    other_unit = data['unidade'].first.merge('id' => SecureRandom.uuid, 'nome' => 'Sul')
    data['unidade'] << other_unit
    data['profissional'] << data['profissional'].first.merge('id' => SecureRandom.uuid, 'unidade_id' => other_unit['id'], 'nome' => 'Dra Ana  Souza')
    import

    expect(account.professionals.sole.clinic_units.map(&:name)).to contain_exactly('Centro', 'Sul')
  end

  it 'writes nothing in a dry-run and still reports what it would do' do
    report = import(apply: false)

    expect(report.counts['Unidade']['criados']).to eq(1)
    expect(account.clinic_units.count).to eq(0)
    expect(account.reload.account_ai_profile).to be_nil
  end

  it 'does not duplicate when applied again' do
    import
    report = import

    expect(account.clinic_units.count).to eq(1)
    expect(account.professionals.count).to eq(1)
    expect(ProfessionalPrice.count).to eq(2)
    expect(report.counts.except('Agenda do profissional').values.sum { |result| result.fetch('criados', 0) }).to eq(0)
    expect(report.counts['Preço (PPCP)']).to eq('sem mudança' => 2)
  end

  it 'reports when the account has no clinic in the Dashboard' do
    data['clinica'].clear

    expect(import.errors).to eq(["Nenhuma clínica do Dashboard com account_id #{account.id}"])
  end
end
