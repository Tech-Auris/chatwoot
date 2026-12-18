require 'rails_helper'

RSpec.describe Clinic::Readiness do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:unit) do
    create(:clinic_unit, account: account, street: 'Rua A', number: '10', city: 'São Paulo', state: 'SP', zip_code: '01001000',
                         phones: [{ sector: 'Recepção', number: '1133334444' }], specific_rules: ['Chegar 10 min antes'])
  end
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit, price_state: 'amount', base_price_cents: 20_000, duration_minutes: 30) }
  let(:professional) { create(:professional, account: account).tap { |pro| pro.update!(specialty_names: ['Dermatologia']) } }
  let(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }

  def readiness
    described_class.new(account.reload).as_json
  end

  def item(key)
    readiness[:items].find { |entry| entry[:key] == key }
  end

  def build_complete_clinic
    create(:account_ai_profile, account: account, objective: 'Agendar consultas', scope: 'Dermatologia',
                                restrictions: ['NUNCA informar preço de memória'])
    unit.business_hours.create!(weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00')
    unit.price_tables.create!(name: 'Padrão')
    create(:clinic_insurer, clinic_unit: unit)
    link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 20_000)
    link.schedules.create!(weekday: 1, starts_at: '08:00', ends_at: '12:00')
  end

  it 'scores an empty clinic at zero, locked and red' do
    expect(readiness).to include(score: 0, raw_score: 0, locked: true, band: 'red', essential_progress: { done: 0, total: 4 })
    expect(readiness[:essentials].pluck(:key)).to eq(%w[identity unit business_hours procedure professional])
    expect(readiness[:items].pluck(:key)).not_to include('schedules')
  end

  it 'scores a complete clinic at 100, green' do
    build_complete_clinic

    expect(readiness).to include(score: 100, locked: false, band: 'green', pending_count: 0, essential_progress: { done: 4, total: 4 })
    expect(readiness[:items].pluck(:key)).to eq(%w[identity units contact business_hours private_care procedures professionals schedules links
                                                   zip_code specific_rules])
  end

  it 'caps the score at 40 while an essential is missing, keeping the raw score' do
    build_complete_clinic
    account.account_ai_profile.destroy!

    # 8.25 of 9.25 weight points done; the identity is the Auris team's, so the manager still has 4 of 4.
    expect(readiness).to include(score: 40, raw_score: 89, locked: true, band: 'red', essential_progress: { done: 4, total: 4 })
    expect(item('identity')[:detail][:problems].pluck(:code).uniq).to eq(['blank'])
  end

  it 'is yellow between 50 and 79' do
    build_complete_clinic
    unit.price_tables.destroy_all
    unit.update!(zip_code: nil, specific_rules: [])
    link.schedules.destroy_all

    # 7 of 9.25 weight points
    expect(readiness).to include(score: 76, locked: false, band: 'yellow')
  end

  it 'asks for the duration only when the agenda tool is on' do
    build_complete_clinic
    procedure.update!(duration_minutes: nil)
    expect(item('procedures')).to include(pct: 1.0, done: true)

    create(:account_ai_tool, account: account, ai_tool: create(:ai_tool, key: 'agenda_agent'))
    expect(item('procedures')).to include(pct: 0.0, detail: { total: 1, missing: 1, requires_duration: true })
    expect(readiness[:essentials].find { |entry| entry[:key] == 'procedure' }[:done]).to be(true)
  end

  it 'flags identity texts the AI would read wrong' do
    build_complete_clinic
    account.account_ai_profile.update!(assistant_role: 'secretária virtual que responde pacientes o dia inteiro pelo WhatsApp',
                                       scope: 'Responder pacientes')

    expect(item('identity')).to include(pct: 0.6)
    expect(item('identity')[:detail][:problems].pluck(:code)).to eq(%w[long goal])
    expect(readiness[:locked]).to be(false)
  end

  it 'counts the plan usage against the account limits, 1 by default' do
    build_complete_clinic
    expect(readiness[:plan_usage]).to include({ key: 'units', used: 1, limit: 1 }, { key: 'professionals', used: 1, limit: 1 })

    account.update!(limits: { 'clinic_units' => 3, 'professionals' => 5 })
    expect(readiness[:plan_usage]).to include({ key: 'units', used: 1, limit: 3 }, { key: 'professionals', used: 1, limit: 5 })
  end

  it 'lists each unit, the least ready first, only with more than one unit' do
    build_complete_clinic
    expect(readiness[:units]).to eq([])

    other = create(:clinic_unit, account: account, name: 'Anexo')
    expect(readiness[:units].pluck(:id)).to eq([other.id, unit.id])
    expect(readiness[:units].first).to include(locked: true, band: 'red', next_essential: 'unit', next_item: { key: 'contact', detail: {} })
    expect(readiness[:units].last).to include(score: 100, next_essential: nil)
  end
end
