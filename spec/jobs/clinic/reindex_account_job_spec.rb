require 'rails_helper'

RSpec.describe Clinic::ReindexAccountJob do
  let(:account) { create(:account) }

  before { Redis::Alfred.delete(described_class.lock_key(account.id)) }

  it 'is scheduled once for a burst of base-layer changes, and rebuilds the index' do
    unit = nil
    expect do
      unit = create(:clinic_unit, account: account, name: 'Centro')
      create(:clinic_procedure, clinic_unit: unit, name: 'Limpeza de pele')
      create(:professional, account: account, name: 'Ana')
    end.to have_enqueued_job(described_class).with(account.id).exactly(:once)

    described_class.perform_now(account.id)

    expect(ClinicSearchEntry.where(account: account).pluck(:titulo)).to include('Centro', 'Limpeza de pele', 'Ana')
  end

  it 'is scheduled when a record is destroyed' do
    unit = create(:clinic_unit, account: account)
    insurer = create(:clinic_insurer, clinic_unit: unit)
    Redis::Alfred.delete(described_class.lock_key(account.id))

    expect { insurer.destroy! }.to have_enqueued_job(described_class).with(account.id)
  end
end
