require 'rails_helper'

RSpec.describe Billing::ExpireUpgradeOrdersJob do
  let(:asaas) { instance_double(Integrations::Asaas::Client) }

  before do
    allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
    allow(asaas).to receive(:delete_installment)
  end

  it 'cancels the orders left unpaid for 3 days and takes their AsaaS charge down' do
    expired = create(:upgrade_order, payment_method: 'card', installments: 3, asaas_installment_id: 'ins_old', created_at: 4.days.ago)
    recent = create(:upgrade_order, created_at: 1.day.ago)
    paid = create(:upgrade_order, status: 'paid', created_at: 5.days.ago)

    described_class.perform_now

    expect(expired.reload.status).to eq('cancelled')
    expect(asaas).to have_received(:delete_installment).with('ins_old')
    expect(recent.reload.status).to eq('pending')
    expect(paid.reload.status).to eq('paid')
  end
end
