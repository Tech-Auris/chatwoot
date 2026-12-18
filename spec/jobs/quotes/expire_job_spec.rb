require 'rails_helper'

RSpec.describe Quotes::ExpireJob do
  it 'expires the proposals out with the patient past their validity' do
    late = create(:quote, status: :viewed)
    late.update_columns(valid_until: Date.yesterday) # rubocop:disable Rails/SkipsModelValidations
    approved = create(:quote, status: :approved)
    approved.update_columns(valid_until: Date.yesterday) # rubocop:disable Rails/SkipsModelValidations
    current = create(:quote, status: :sent)

    described_class.perform_now

    expect([late.reload.status, approved.reload.status, current.reload.status]).to eq(%w[expired approved sent])
    expect(late.events.last.event).to eq('expired')
  end
end
