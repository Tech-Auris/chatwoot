require 'rails_helper'

RSpec.describe ClinicalRecord do
  let(:account) { create(:account, erp_enabled: true) }
  let(:record) { create(:clinical_record, account: account) }

  it 'keeps only the template fields and upper-cases the CID codes' do
    record.update!(data: { answers: { complaint: 'Tosse', other: 'x' }, diagnoses: [{ code: 'j45.9', description: 'Asma' }] })

    expect(record.reload.answers).to eq('complaint' => 'Tosse')
    expect(record.diagnoses).to eq([{ 'code' => 'J45.9', 'description' => 'Asma' }])
  end

  it 'refuses a code outside the CID-10 format' do
    expect(record.update(data: { answers: { complaint: 'Tosse' }, diagnoses: [{ code: 'asma' }] })).to be(false)
  end

  it 'does not finalize an empty entry' do
    record.update!(data: {})

    expect { record.finalize! }.to raise_error(ActiveRecord::RecordInvalid)
  end

  describe 'once finalized' do
    before { record.finalize! }

    it 'can be neither edited nor deleted' do
      expect(record.reload).to be_finalized
      expect { record.update!(data: { answers: { complaint: 'Outra' } }) }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { record.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it 'takes addenda, which are immutable too' do
      addendum = record.addenda.create!(account: account, professional: record.professional, content: 'Corrige a dose')

      expect { addendum.update!(content: 'outro') }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { addendum.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end
  end

  it 'takes no addendum while a draft' do
    expect(record.addenda.create(account: account, professional: record.professional, content: 'x')).not_to be_persisted
  end

  it 'fills {{cid}} of a text entry when finalized' do
    text_record = create(:clinical_record, account: account, kind: 'certificate', fields: [],
                                           content: { text: 'CID: {{cid}}', diagnoses: [{ code: 'J45' }] }.to_json)

    text_record.finalize!

    expect(text_record.reload.text).to eq('CID: J45')
  end

  it 'logs the change of content without its value' do
    record.update!(data: { answers: { complaint: 'Febre' } })

    log = ActivityLog.where(auditable_type: 'ClinicalRecord', auditable_id: record.id, action: 'update').last
    expect(log.audited_changes['content']).to eq([ActivityLog::FILTERED, ActivityLog::FILTERED])
  end

  it 'keeps the patient from being deleted' do
    expect(record.patient.destroy).to be(false)
  end

  it 'stores the content encrypted' do
    skip('encryption keys missing; see run_mfa_spec workflow') unless Chatwoot.encryption_configured?

    raw = described_class.connection.select_value("SELECT content FROM clinical_records WHERE id = #{record.id}")
    expect(raw).not_to include('Dor de cabeça')
    expect(record.reload.answers).to eq('complaint' => 'Dor de cabeça')
  end
end
