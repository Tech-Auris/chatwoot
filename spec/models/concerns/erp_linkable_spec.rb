require 'rails_helper'

RSpec.describe ErpLinkable do
  let(:erp) { create(:erp_source) }
  let(:account) { create(:account, erp_source: erp) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:items) { [{ code: '3', name: 'Consulta' }] }
  let(:fake_source) do
    list = items
    Class.new(ErpCatalog::Source) do
      define_method(:categories) { %w[procedures plans] }
      define_method(:fetch) { |_category, _scope| list }
    end
  end

  before do
    stub_const('FakeCatalogSource', fake_source)
    stub_const('ErpCatalog::Source::SOURCES', { erp.id => 'FakeCatalogSource' })
    create(:account_integration, account: account, erp_source: erp)
    Current.user = admin
  end

  after { Current.reset }

  it 'saves an item of the ERP with its name from the ERP' do
    procedure.update!(integration_code: '3', integration_name: 'from the browser')

    expect(procedure.reload.integration_name).to eq('Consulta')
  end

  it 'lets several records share one item' do
    other = create(:clinic_procedure, clinic_unit: unit)
    procedure.update!(integration_code: '3')

    expect(other.update(integration_code: '3')).to be(true)
  end

  it 'refuses a code the ERP does not list' do
    expect(procedure.update(integration_code: '99')).to be(false)
    expect(procedure.errors[:base].first).to include('99')
  end

  it 'always unlinks' do
    procedure.update!(integration_code: '3')

    procedure.update!(integration_code: '')

    expect(procedure.reload.slice(:integration_code, :integration_name)).to eq('integration_code' => nil, 'integration_name' => nil)
  end

  it 'refuses a category the ERP cannot list' do
    expect(create(:professional, account: account).update(integration_code: '3')).to be(false)
  end

  it 'refuses a new code while the ERP is out' do
    allow_any_instance_of(FakeCatalogSource).to receive(:fetch).and_raise(ErpCatalog::Source::Error, 'down') # rubocop:disable RSpec/AnyInstance

    expect(procedure.update(integration_code: '3')).to be(false)
    expect(procedure.errors[:base].first).to include('down')
  end

  it 'checks a plan in the plans of its insurer' do
    insurer = create(:clinic_insurer, clinic_unit: unit)
    plan = create(:clinic_insurance_plan, clinic_insurer: insurer)
    allow_any_instance_of(FakeCatalogSource).to receive(:fetch).with('plans', nil).and_return([]) # rubocop:disable RSpec/AnyInstance

    expect(plan.update(integration_code: '3')).to be(false)
  end

  it 'lets the Auris team save any code' do
    Current.user = create(:super_admin)

    expect(procedure.update(integration_code: '77')).to be(true)
    procedure.update!(integration_code: '3')
    expect(procedure.reload.integration_name).to eq('Consulta')
  end

  it 'saves the code as is without a user (imports)' do
    Current.reset

    expect(procedure.update(integration_code: '99')).to be(true)
  end

  it 'saves the code as is without an ERP connected' do
    account.account_integrations.destroy_all

    expect(procedure.update(integration_code: 'livre')).to be(true)
  end
end
