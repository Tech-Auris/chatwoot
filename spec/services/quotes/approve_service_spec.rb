require 'rails_helper'

RSpec.describe Quotes::ApproveService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:quote) { create(:quote, account: account, installments_count: 3, status: :sent) }

  it 'approves for the team and records the monthly installments' do
    user = create(:user, account: account)

    travel_to Time.zone.local(2026, 12, 17, 10) do
      described_class.new(quote: quote, via: :staff, user: user).perform
    end

    expect(quote.reload).to be_approved
    expect(quote.approved_via).to eq('staff')
    expect(quote.approved_by).to eq(user)
    expect(quote.events.last.metadata['installments']).to eq([
                                                               { 'number' => 1, 'due_on' => '2026-12-17', 'amount_cents' => 10_000 },
                                                               { 'number' => 2, 'due_on' => '2027-01-17', 'amount_cents' => 10_000 },
                                                               { 'number' => 3, 'due_on' => '2027-02-17', 'amount_cents' => 10_000 }
                                                             ])
  end

  it 'lets the patient approve only while the proposal is valid' do
    quote.update_columns(valid_until: Date.yesterday) # rubocop:disable Rails/SkipsModelValidations

    expect { described_class.new(quote: quote, via: :patient_link).perform }.to raise_error(Quote::InvalidTransition)
    expect(quote.reload).to be_sent
  end

  it 'records the patient as the one who approved through the link' do
    described_class.new(quote: quote, via: :patient_link).perform

    expect(quote.reload.approved_via).to eq('patient_link')
    expect(quote.events.last.actor).to eq(quote.patient)
  end
end
