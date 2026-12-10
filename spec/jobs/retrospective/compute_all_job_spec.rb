require 'rails_helper'

RSpec.describe Retrospective::ComputeAllJob do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let!(:account) { create(:account) }
  let!(:switched_off) { create(:account) }

  before do
    account.enable_features!('retrospective_2026')
    switched_off.disable_features!('retrospective_2026')
    account.update!(internal_attributes: { 'retrospective_2026' => { 'to' => 'preview' } })
  end

  it 'computes every participating account with the official cut-off, overwriting the preview' do
    travel_to(tz.local(2026, 12, 15, 3)) { described_class.perform_now }

    expect(account.reload.internal_attributes['retrospective_2026']['to']).to eq(tz.local(2026, 12, 14).end_of_day.iso8601)
    expect(switched_off.reload.internal_attributes).not_to have_key('retrospective_2026')
  end

  it 'does nothing after 2026' do
    travel_to(tz.local(2027, 12, 15, 3)) { described_class.perform_now }

    expect(account.reload.internal_attributes['retrospective_2026']['to']).to eq('preview')
  end
end
