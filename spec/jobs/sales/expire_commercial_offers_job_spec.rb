require 'rails_helper'

RSpec.describe Sales::ExpireCommercialOffersJob do
  let(:asaas) { instance_double(Integrations::Asaas::Client) }
  let(:account) { create(:account, limits: { 'inboxes' => 2 }) }

  before do
    create(:account_subscription, account: account)
    allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
    allow(asaas).to receive(:delete_installment)
  end

  it 'expires an unpaid offer past its link, takes the card charge down and changes nothing on the account' do
    offer = create(:commercial_offer, account: account, asaas_installment_id: 'inst_1', installments: 3, payment_method: 'card')
    open_offer = create(:commercial_offer, account: account)
    offer.update!(expires_at: 1.minute.ago)

    described_class.perform_now

    expect(offer.reload).to be_status_expired
    expect(open_offer.reload).to be_status_sent
    expect(asaas).to have_received(:delete_installment).with('inst_1')
    expect(account.account_subscription.items).to be_empty
    expect(account.reload.limits).to eq('inboxes' => 2)
    expect(UpgradeOrder.count).to eq(0)
    expect(account.billing_events.where(event: 'offer_expired').count).to eq(1)
  end
end
