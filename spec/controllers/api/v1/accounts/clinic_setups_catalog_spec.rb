require 'rails_helper'

RSpec.describe 'Clinic guided setup catalog API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true, limits: { 'clinic_units' => 2 }) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { admin.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_setup" }
  let!(:centro) { create(:clinic_unit, account: account, name: 'Centro', created_at: 2.days.ago) }
  let!(:sul) { create(:clinic_unit, account: account, name: 'Sul', created_at: 1.day.ago) }
  let!(:consultas) { create(:procedure_category_kind, key: 'consultations', name: 'Consultas') }

  def save_insurers(price_tables: [], insurers: [])
    put "#{url}/insurers", params: { price_tables: price_tables, insurers: insurers }, headers: headers, as: :json
  end

  def procedure_item(overrides = {})
    { name: 'Consulta', category: { kind_id: consultas.id }, unit_ids: [centro.id], duration_minutes: 30, ai_bookable: true,
      requires_specific_professional: true, price_state: 'amount', base_price_cents: 30_000, table_prices: [], coverages: [] }.merge(overrides)
  end

  def save_procedures(*items)
    put "#{url}/procedures", params: { procedures: items }, headers: headers, as: :json
  end

  describe 'PUT /clinic_setup/insurers' do
    it 'saves the tables and insurers by name across the marked units, with the Particular table in every unit', :aggregate_failures do
      save_insurers(
        price_tables: [{ name: 'Tabela social', unit_ids: [centro.id, sul.id] }],
        insurers: [{ name: 'Unimed', all_plans: false, plans: %w[Executivo Premium], notes: 'Exige guia', unit_ids: [centro.id] },
                   { name: 'Bradesco', all_plans: true, all_procedures: true, plans: [], unit_ids: [centro.id, sul.id] }]
      )

      expect(response).to have_http_status(:no_content)
      expect(centro.price_tables.active.pluck(:name)).to contain_exactly('Particular', 'Tabela social')
      expect(sul.price_tables.active.pluck(:name)).to contain_exactly('Particular', 'Tabela social')
      unimed = centro.insurers.find_by(name: 'Unimed')
      expect(unimed).to have_attributes(plans_scope: 'listed', procedures_scope: 'listed', notes: 'Exige guia')
      expect(unimed.plans.active.pluck(:name)).to eq(%w[Executivo Premium])
      expect(sul.insurers.pluck(:name)).to eq(['Bradesco'])
      expect(sul.insurers.first).to have_attributes(plans_scope: 'all', procedures_scope: 'all')
      expect([centro.reload, sul.reload].map(&:insurance_acceptance)).to eq(%w[listed listed])
    end

    it 'renames, unmarks and removes without deleting, and marks the clinic private only without insurers', :aggregate_failures do
      save_insurers(price_tables: [{ name: 'Social', unit_ids: [centro.id, sul.id] }],
                    insurers: [{ name: 'Unimed', all_plans: false, plans: %w[Executivo Premium], unit_ids: [centro.id, sul.id] }])

      save_insurers(price_tables: [{ name: 'Tabela social', original_name: 'Social', unit_ids: [centro.id] }],
                    insurers: [{ name: 'Unimed', all_plans: false, plans: ['Premium'], unit_ids: [centro.id] }])

      expect(centro.price_tables.active.pluck(:name)).to contain_exactly('Particular', 'Tabela social')
      expect(sul.price_tables.find_by(name: 'Social').active).to be(false)
      expect(centro.insurers.first.plans.active.pluck(:name)).to eq(['Premium'])
      expect(centro.insurers.first.plans.count).to eq(2)
      expect(sul.insurers.first.active).to be(false)
      expect(sul.reload.insurance_acceptance).to eq('none')

      save_insurers
      expect(ClinicInsurer.where(clinic_unit: [centro, sul]).count).to eq(2)
      expect(ClinicInsurer.active.where(clinic_unit: [centro, sul])).to be_empty
      expect(centro.price_tables.active.pluck(:name)).to eq(['Particular'])
      expect([centro.reload, sul.reload].map(&:insurance_acceptance)).to eq(%w[none none])

      get url, headers: headers, as: :json
      expect(response.parsed_body['payload']['counts']).to include('insurers' => 0, 'price_tables' => 0, 'private_only' => true)
    end

    it 'keeps agents out' do
      put "#{url}/insurers", params: { insurers: [] }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PUT /clinic_setup/procedures' do
    before do
      save_insurers(price_tables: [{ name: 'Social', unit_ids: [centro.id, sul.id] }],
                    insurers: [{ name: 'Unimed', all_plans: false, plans: ['Premium'], unit_ids: [centro.id, sul.id] }])
    end

    it 'saves each procedure in its units with category, duration, table prices and coverages', :aggregate_failures do
      save_procedures(
        procedure_item(unit_ids: [centro.id, sul.id], notes: 'Jejum de 8 horas',
                       table_prices: [{ table: 'Social', price_state: 'amount', amount_cents: 15_000, active: true }]),
        procedure_item(name: 'Peeling', category: { name: 'Estética facial' }, requires_specific_professional: false,
                       price_state: 'on_request', base_price_cents: nil, coverages: [{ insurer: 'Unimed', plan: 'Premium' }])
      )

      expect(response).to have_http_status(:no_content)
      consulta = centro.procedures.find_by(name: 'Consulta')
      expect(consulta).to have_attributes(duration_minutes: 30, price_state: 'amount', base_price_cents: 30_000, notes: 'Jejum de 8 horas')
      expect(consulta.category.kind).to eq(consultas)
      expect(consulta.table_prices.first).to have_attributes(price_state: 'amount', amount_cents: 15_000)
      expect(sul.procedures.pluck(:name)).to eq(['Consulta'])
      peeling = centro.procedures.find_by(name: 'Peeling')
      expect(peeling).to have_attributes(price_state: 'on_request', ai_bookable: false)
      expect(peeling.category).to have_attributes(name: 'Estética facial')
      expect(peeling.coverages.first.clinic_insurance_plan.name).to eq('Premium')
    end

    it 'keeps a procedure imported without a price unset instead of saving it as zero' do
      save_procedures(procedure_item(price_state: 'unset', base_price_cents: nil))

      expect(response).to have_http_status(:no_content)
      expect(centro.procedures.find_by(name: 'Consulta')).to have_attributes(price_state: 'unset', base_price_cents: nil)
    end

    it 'is idempotent by name, renames and deactivates what was removed or unmarked' do
      save_procedures(procedure_item(unit_ids: [centro.id, sul.id]), procedure_item(name: 'Retorno'))
      save_procedures(procedure_item(name: 'Consulta inicial', original_name: 'Consulta', unit_ids: [centro.id]))

      expect(centro.procedures.count).to eq(2)
      expect(centro.procedures.active.pluck(:name)).to eq(['Consulta inicial'])
      expect(sul.procedures.first.active).to be(false)
    end
  end

  describe 'POST /clinic_setup/professionals' do
    before do
      save_insurers(price_tables: [{ name: 'Social', unit_ids: [centro.id] }],
                    insurers: [{ name: 'Unimed', all_plans: false, plans: ['Premium'], unit_ids: [centro.id] },
                               { name: 'Amil', all_plans: true, plans: [], unit_ids: [centro.id] }])
      save_procedures(procedure_item(table_prices: [{ table: 'Social', price_state: 'amount', amount_cents: 15_000, active: true }]))
      account.specialties.create!(name: 'Dermatologia')
    end

    let(:professional_params) do
      { prefix: 'dra', name: 'Helena Prado', specialties: %w[dermatologia Tricologia], unit_ids: [centro.id], insurers: ['Unimed'],
        procedures: [{ name: 'Consulta', tables_off: [], plans: [{ insurer: 'Unimed', plan: 'Premium' }] }] }
    end

    it 'creates the professional with a pending new specialty, the insurers taken and the price lines' do
      post "#{url}/professionals", params: professional_params, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      professional = account.professionals.find(response.parsed_body['payload']['id'])
      expect(professional).to have_attributes(prefix: 'dra', name: 'Helena Prado')
      expect(professional.specialties.map(&:name)).to contain_exactly('Dermatologia', 'Tricologia')
      expect(account.specialties.find_by(name: 'Tricologia').pending_review).to be(true)
      link = professional.professional_units.first
      expect(link.insurers_scope).to eq('listed')
      expect(link.insurer_rules.map { |rule| rule.clinic_insurer.name }).to eq(['Unimed'])
      lines = link.prices.active.map do |price|
        [price.clinic_price_table&.name, price.clinic_insurance_plan&.name, price.price_state, price.amount_cents]
      end
      expect(lines).to contain_exactly([nil, nil, 'amount', 30_000], ['Social', nil, 'amount', 15_000], [nil, 'Premium', 'covered', nil])
    end

    it 'finds the professional by name, keeps existing prices and deactivates what was unmarked' do
      post "#{url}/professionals", params: professional_params, headers: headers, as: :json
      professional = account.professionals.find(response.parsed_body['payload']['id'])
      professional.professional_units.first.prices.find_by(clinic_price_table_id: nil, clinic_insurer_id: nil).update!(amount_cents: 35_000)

      post "#{url}/professionals", headers: headers, as: :json,
                                   params: professional_params.merge(insurers: %w[Unimed Amil],
                                                                     procedures: [{ name: 'Consulta', tables_off: ['Social'], plans: [] }])

      expect(account.professionals.count).to eq(1)
      link = professional.professional_units.first.reload
      expect(link.insurers_scope).to eq('all')
      expect(link.prices.active.map { |price| [price.clinic_price_table_id, price.clinic_insurer_id, price.amount_cents] })
        .to eq([[nil, nil, 35_000]])
      expect(link.prices.count).to eq(3)
    end
  end

  describe 'GET /clinic_setup/catalog' do
    it 'prefills blocks 3–5 grouped by name, with the table prices, coverages and professional links' do
      save_insurers(price_tables: [{ name: 'Social', unit_ids: [centro.id, sul.id] }],
                    insurers: [{ name: 'Unimed', all_plans: false, plans: ['Premium'], unit_ids: [centro.id, sul.id] }])
      save_procedures(procedure_item(unit_ids: [centro.id, sul.id], requires_specific_professional: false,
                                     table_prices: [{ table: 'Social', price_state: 'on_request', active: true }],
                                     coverages: [{ insurer: 'Unimed', plan: nil }]))
      post "#{url}/professionals", headers: headers, as: :json, params: {
        prefix: 'dr', name: 'Lucas Lopes', specialties: ['Clínica geral'], unit_ids: [centro.id], insurers: ['Unimed'],
        procedures: [{ name: 'Consulta', tables_off: ['Social'], plans: [{ insurer: 'Unimed', plan: nil }] }]
      }

      get "#{url}/catalog", headers: headers, as: :json

      payload = response.parsed_body['payload']
      expect(payload['private_only']).to be(false)
      expect(payload['price_tables']).to eq([{ 'name' => 'Social', 'unit_ids' => [centro.id, sul.id] }])
      expect(payload['insurers']).to eq([{ 'name' => 'Unimed', 'notes' => '', 'unit_ids' => [centro.id, sul.id], 'all_plans' => false,
                                           'all_procedures' => false, 'plans' => ['Premium'] }])
      expect(payload['category_kinds']).to eq([{ 'id' => consultas.id, 'key' => 'consultations', 'name' => 'Consultas' }])
      expect(payload['procedures'].first).to include(
        'name' => 'Consulta', 'unit_ids' => [centro.id, sul.id], 'duration_minutes' => 30,
        'category' => { 'kind_id' => consultas.id, 'name' => 'Consultas' },
        'table_prices' => [{ 'table' => 'Social', 'price_state' => 'on_request', 'amount_cents' => nil, 'active' => true }],
        'coverages' => [{ 'insurer' => 'Unimed', 'plan' => nil }]
      )
      expect(payload['specialties']).to eq([{ 'name' => 'Clínica geral', 'pending_review' => true }])
      expect(payload['professionals'].first).to include(
        'prefix' => 'dr', 'name' => 'Lucas Lopes', 'unit_ids' => [centro.id], 'insurers' => ['Unimed'],
        'procedures' => [{ 'name' => 'Consulta', 'tables_off' => ['Social'], 'plans' => [{ 'insurer' => 'Unimed', 'plan' => nil }] }]
      )
    end
  end
end
