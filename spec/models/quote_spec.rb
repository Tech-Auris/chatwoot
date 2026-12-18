require 'rails_helper'

RSpec.describe Quote do
  let(:account) { create(:account, erp_enabled: true) }

  it 'numbers the proposals per clinic and defaults the validity to 15 days' do
    first = create(:quote, account: account)
    second = create(:quote, account: account)
    other_clinic = create(:quote)

    expect([first.display_number, second.display_number, other_clinic.display_number]).to eq(%w[P-0001 P-0002 P-0001])
    expect(first.valid_until).to eq(Date.current + 15.days)
    expect(first.public_token).to be_present
  end

  it 'keeps the snapshot of the item when the procedure changes' do
    unit = create(:clinic_unit, account: account)
    procedure = create(:clinic_procedure, clinic_unit: unit, name: 'Limpeza', price_state: 'amount', base_price_cents: 20_000)
    quote = create(:quote, account: account, clinic_unit: unit,
                           items_attributes: [{ clinic_procedure_id: procedure.id, quantity: 2, unit_amount_cents: 20_000 }])

    procedure.update!(name: 'Profilaxia', base_price_cents: 35_000)

    item = quote.reload.items.first
    expect([item.name, item.unit_amount_cents, quote.total_cents]).to eq(['Limpeza', 20_000, 40_000])
  end

  it 'refuses a procedure of another unit' do
    procedure = create(:clinic_procedure, clinic_unit: create(:clinic_unit, account: account))
    quote = build(:quote, account: account, items_attributes: [{ clinic_procedure_id: procedure.id, quantity: 1, unit_amount_cents: 1 }])

    expect(quote).not_to be_valid
  end

  it 'only moves along the allowed transitions and records who did it' do
    user = create(:user, account: account)
    quote = create(:quote, account: account)

    expect { quote.transition!(:executed, actor: user) }.to raise_error(Quote::InvalidTransition)
    quote.transition!(:rejected, actor: user)

    expect(quote.reload).to be_rejected
    expect(quote.events.last.slice(:event, :actor_id)).to eq('event' => 'rejected', 'actor_id' => user.id)
  end

  it 'keeps a patient with proposals from being deleted and moves them on a merge' do
    quote = create(:quote, account: account)
    patient = quote.patient

    expect(patient.destroy).to be(false)

    other = create(:patient, account: account)
    keeper = Patients::MergeService.new(other, patient).perform
    expect(quote.reload.patient_id).to eq(keeper.id)
  end
end
