require 'rails_helper'

RSpec.describe Clinic::HybridSearch do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:centro) { create(:clinic_unit, account: account, name: 'Centro') }
  let(:sul) { create(:clinic_unit, account: account, name: 'Zona Sul') }
  let(:ana) { create(:professional, account: account, prefix: 'dra', name: 'Ana Souza') }
  let!(:dermato) do
    create(:clinic_procedure, clinic_unit: centro, name: 'Consulta dermatológica', description: 'Avaliação de manchas e acne',
                              price_state: 'amount', base_price_cents: 20_000)
  end

  def axis(index)
    Array.new(1536, 0.0).tap { |vector| vector[index] = 1.0 }
  end

  def search(query, **)
    described_class.new(account: account, query: query, **).perform
  end

  before do
    create(:clinic_procedure, clinic_unit: sul, name: 'Eletrocardiograma', description: 'Exame do coração')
    create(:professional_unit, professional: ana, clinic_unit: centro)
    allow(Clinic::Embedding).to receive(:query_vector).and_return(nil)
    Clinic::SearchIndexer.new(account).perform
  end

  it 'finds by the exact name, with extra words in the question' do
    expect(search('Dra. Ana Souza').first).to include(entity_type: 'profissional', titulo: 'Dra. Ana Souza')
    expect(search('quero marcar uma consulta dermatológica amanhã').first[:titulo]).to eq('Consulta dermatológica')
  end

  it 'finds through typos and missing accents' do
    expect(search('Ana Sousa').first[:titulo]).to eq('Dra. Ana Souza')
    expect(search('eletrocardiogrma').first[:titulo]).to eq('Eletrocardiograma')
  end

  it 'finds by concept through the embedding' do
    ClinicSearchEntry.where(entity_type: 'procedimento').find_each do |entry|
      entry.update!(embedding: axis(entry.entity_id == dermato.id ? 0 : 1), embedded_digest: entry.content_digest)
    end
    allow(Clinic::Embedding).to receive(:query_vector).with('problema de pele').and_return(axis(0))

    result = search('problema de pele', entity_types: ['procedimento'])
    expect(result.first).to include(entity_type: 'procedimento', titulo: 'Consulta dermatológica')
    expect(result.first.keys).to eq(%i[entity_type titulo texto refs score])
    expect(result.first[:refs]).to include('procedure_id' => dermato.id)
  end

  it 'still finds an entry without an embedding lexically' do
    expect(ClinicSearchEntry.where.not(embedding: nil)).to be_empty
    expect(search('manchas').map { |item| item[:titulo] }).to include('Consulta dermatológica')
  end

  it 'filters by entity type and by unit, by id or name, keeping account-wide entries' do
    types = search('Consulta dermatológica', entity_types: %w[ppcp_preco unidade]).pluck(:entity_type)
    expect(types).to include('ppcp_preco')
    expect(types).to all(be_in(%w[ppcp_preco unidade]))
    expect(search('Consulta', entity_types: ['procedimento']).pluck(:entity_type).uniq).to eq(['procedimento'])

    expect(search('Eletrocardiograma', unit: centro.id).pluck(:titulo)).not_to include('Eletrocardiograma')
    expect(search('Eletrocardiograma', unit: 'zona sul').first[:titulo]).to eq('Eletrocardiograma')
  end

  it 'answers nothing for another account or a blank query' do
    expect(described_class.new(account: create(:account), query: 'Ana').perform).to be_empty
    expect(search(' ')).to be_empty
  end
end
