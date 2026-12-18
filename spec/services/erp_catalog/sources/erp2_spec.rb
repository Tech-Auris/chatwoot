require 'rails_helper'

RSpec.describe ErpCatalog::Sources::Erp2 do
  subject(:source) { described_class.new(integration) }

  let(:api) { 'https://erp.example.com/v1/api' }
  let(:erp_source) { create(:erp_source, :with_fields, api_url: "#{api}/") }
  let(:integration) { create(:account_integration, erp_source: erp_source, config: { 'access_token' => 'tok-123' }) }

  def stub_api(path, content, query: hash_including({}), status: 200)
    stub_request(:get, "#{api}/#{path}").with(query: query, headers: { 'x-access-token' => 'tok-123' })
                                        .to_return(status: status, body: { success: status == 200, content: content }.to_json,
                                                   headers: { 'Content-Type' => 'application/json' })
  end

  before do
    stub_api('procedures/list', [{ procedimento_id: 3, nome: 'Consulta' }, { procedimento_id: 4, nome: 'Eletrocardiograma' }])
    stub_api('professional/list', [{ profissional_id: 25, nome: 'Dra. Ana' }], query: { ativo: '1' })
    stub_api('company/list-unity', { matriz: [{ unidade_id: 0, nome_fantasia: 'Matriz' }], unidades: [{ unidade_id: 2, nome_fantasia: 'Centro' }] })
    stub_api('insurance/list', [{ convenio_id: 9, nome: 'Unimed', planos: [{ plano_id: 91, plano: 'Unimed Flex' }] }])
  end

  it 'lists every category with the ERP ids as codes' do
    expect(source.items('procedures')).to eq([{ code: '3', name: 'Consulta' }, { code: '4', name: 'Eletrocardiograma' }])
    expect(source.items('professionals')).to eq([{ code: '25', name: 'Dra. Ana' }])
    expect(source.items('units')).to eq([{ code: '0', name: 'Matriz' }, { code: '2', name: 'Centro' }])
    expect(source.items('insurers')).to eq([{ code: '9', name: 'Unimed' }])
  end

  it 'lists the plans of the insurer given as scope' do
    expect(source.items('plans', scope: '9')).to eq([{ code: '91', name: 'Unimed Flex' }])
    expect(source.items('plans', scope: '10')).to eq([])
    expect(source.items('plans')).to eq([])
  end

  it 'searches by name ignoring accents and case, up to the limit' do
    stub_api('procedures/list', Array.new(60) { |index| { procedimento_id: index, nome: "Eletrocardiógrafo #{index}" } })

    expect(source.search('procedures', 'ELETROCARDIOGRAFO').size).to eq(ErpCatalog::Source::SEARCH_LIMIT)
    expect(source.search('procedures', 'nada')).to eq([])
  end

  it 'finds an item by its code' do
    expect(source.find('procedures', 3)).to eq(code: '3', name: 'Consulta')
    expect(source.find('procedures', '99')).to be_nil
  end

  it 'raises an error the screen can show when the ERP fails' do
    stub_api('procedures/list', nil, status: 500)

    expect { source.items('procedures') }.to raise_error(ErpCatalog::Source::Error, /500/)
  end
end
