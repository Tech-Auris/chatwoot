require 'rails_helper'

RSpec.describe Clinic::ContextChangeNotifier do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:debounce_key) { format(described_class::DEBOUNCE_KEY, account_id: account.id) }

  before { Redis::Alfred.delete(debounce_key) }

  it 'enqueues one webhook per account for the changes of the debounce window' do
    unit = create(:clinic_unit, account: account)

    expect do
      unit.update!(name: 'Centro')
      unit.save_business_hours!([{ weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' }])
      create(:clinic_insurer, clinic_unit: unit).plans.create!(name: 'Plano A')
    end.not_to have_enqueued_job(Clinic::ContextUpdatedJob)

    Redis::Alfred.delete(debounce_key)
    expect { unit.update!(name: 'Norte') }.to have_enqueued_job(Clinic::ContextUpdatedJob).with(account.id)
  end

  it 'finds the account of the nested records' do
    unit = create(:clinic_unit, account: account)
    link = create(:professional_unit, professional: create(:professional, account: account), clinic_unit: unit)
    procedure = create(:clinic_procedure, clinic_unit: unit)
    Redis::Alfred.delete(debounce_key)

    expect { link.prices.create!(clinic_procedure: procedure, price_state: 'free') }
      .to have_enqueued_job(Clinic::ContextUpdatedJob).with(account.id).at(a_value_within(2.seconds).of(described_class::DEBOUNCE.from_now))
  end
end
