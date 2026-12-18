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

  it 'creates the patient invoice with the approved installments, adding up to the total' do
    quote = create(:quote, account: account, installments_count: 3, status: :sent, discount_kind: 'amount', discount_cents: 1_000)
    quote.items.first.update!(unit_amount_cents: 10_000)
    quote.update!(installments_count: 3)

    travel_to Time.zone.local(2026, 12, 17, 10) do
      described_class.new(quote: quote, via: :patient_link).perform
    end

    invoice = account.clinic_invoices.sole
    expect(invoice).to have_attributes(payer_kind: 'patient', patient: quote.patient, source: quote, total_cents: 9_000)
    expect(invoice.items.sum(:amount_cents)).to eq(9_000)
    expect(invoice.installments.map { |i| [i.number, i.due_on.iso8601, i.amount_cents] })
      .to eq([[1, '2026-12-17', 3_000], [2, '2027-01-17', 3_000], [3, '2027-02-17', 3_000]])
  end
end
