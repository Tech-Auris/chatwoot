require 'rails_helper'

RSpec.describe Clinic::EmbedSearchEntryJob do
  let(:account) { create(:account) }
  let(:entry) do
    ClinicSearchEntry.create!(account: account, entity_type: 'unidade', entity_id: 1, titulo: 'Centro', texto: 'Unidade Centro',
                              content_digest: ClinicSearchEntry.digest('Centro', 'Unidade Centro'))
  end
  let(:vector) { Array.new(1536, 0.5) }

  before { allow(Clinic::Embedding).to receive(:api_key).and_return('sk-test') }

  it 'embeds the pending entries once, skipping them when the text did not change' do
    allow(Clinic::Embedding).to receive(:vectors).with(['Unidade Centro']).and_return([vector])

    described_class.perform_now([entry.id])
    described_class.perform_now([entry.id])

    expect(Clinic::Embedding).to have_received(:vectors).once
    expect(entry.reload).to have_attributes(embedded_digest: entry.content_digest, embedded_at: be_present)
    expect(entry.embedding.size).to eq(1536)
  end

  it 'does nothing without the installation OpenAI key' do
    allow(Clinic::Embedding).to receive(:api_key).and_return(nil)
    allow(Clinic::Embedding).to receive(:vectors)

    described_class.perform_now([entry.id])

    expect(Clinic::Embedding).not_to have_received(:vectors)
    expect(entry.reload.embedding).to be_nil
  end
end
