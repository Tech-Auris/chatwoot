require 'rails_helper'

RSpec.describe Billing::PriceAdjustmentJob do
  include StripeBillingHelpers

  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:account) { create(:account, email_contact: 'contato@clinica.com.br', stripe_customer_id: 'cus_1') }
  let(:adjustment) do
    travel_to(Time.zone.parse('2026-12-07 12:00 -03:00')) do
      PriceAdjustment.create!(stripe_product_id: 'prod_plan', product_name: 'Plano Auris', old_unit_amount: 50_000,
                              new_unit_amount: 55_000, effective_on: Date.new(2027, 2, 1))
    end
  end
  let!(:item) do
    adjustment.items.create!(account: account, stripe_subscription_id: 'sub_1', stripe_subscription_item_id: 'si_plan',
                             old_amount: 45_000, new_amount: 49_500)
  end
  let(:subscription) do
    stripe_subscription(id: 'sub_1', customer: 'cus_1', lines: [stripe_line(id: 'si_plan', product: 'prod_inline', unit_amount: 45_000)])
  end

  let(:mailer) { instance_double(BillingMailer) }
  let(:delivery) { instance_double(ActionMailer::MessageDelivery, deliver_now: true) }

  before do
    allow(BillingMailer).to receive(:with).and_return(mailer)
    allow(mailer).to receive(:price_adjustment).and_return(delivery)
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive(:retrieve_subscription).with('sub_1').and_return(subscription)
    allow(client).to receive(:update_subscription_item)
  end

  def run_on(time)
    travel_to(Time.zone.parse(time)) { described_class.perform_now }
  end

  describe 'the notice' do
    it 'waits until 30 days before the date' do
      run_on('2027-01-01 07:00 -03:00')

      expect(mailer).not_to have_received(:price_adjustment)
      expect(item.reload).to be_status_pending
    end

    it 'e-mails each customer with their amounts on the notice day, once' do
      run_on('2027-01-02 07:00 -03:00')

      expect(BillingMailer).to have_received(:with).with(account: account)
      expect(mailer).to have_received(:price_adjustment).with(item, ['contato@clinica.com.br'])
      expect(item.reload).to have_attributes(status: 'notified', recipients: ['contato@clinica.com.br'])
      expect(item.emailed_at).to be_present
      expect(adjustment.reload).to be_status_notified

      run_on('2027-01-03 07:00 -03:00')
      expect(delivery).to have_received(:deliver_now).once
    end

    it 'leaves the excluded customers alone' do
      item.update!(status: :excluded, new_amount: nil)

      run_on('2027-01-02 07:00 -03:00')

      expect(mailer).not_to have_received(:price_adjustment)
    end

    it 'sends nothing for a cancelled adjustment' do
      adjustment.update!(status: :cancelled)

      run_on('2027-01-02 07:00 -03:00')

      expect(mailer).not_to have_received(:price_adjustment)
    end
  end

  describe 'the change in Stripe' do
    before { run_on('2027-01-02 07:00 -03:00') }

    it 'does nothing before the date' do
      run_on('2027-01-31 07:00 -03:00')

      expect(client).not_to have_received(:update_subscription_item)
    end

    it 'moves the plan line to the new amount on the date, once' do
      run_on('2027-02-01 07:00 -03:00')

      expect(client).to have_received(:update_subscription_item).with(subscription.items.data.first, unit_amount: 49_500).once
      expect(item.reload).to be_status_applied
      expect(adjustment.reload).to have_attributes(status: 'applied', applied_at: be_present)

      run_on('2027-02-02 07:00 -03:00')
      expect(client).to have_received(:update_subscription_item).once
    end

    it 'skips a subscription canceled in the meantime' do
      allow(client).to receive(:retrieve_subscription).and_return(
        stripe_subscription(id: 'sub_1', customer: 'cus_1', status: 'canceled', lines: subscription.items.data.map(&:to_hash))
      )

      run_on('2027-02-01 07:00 -03:00')

      expect(client).not_to have_received(:update_subscription_item)
      expect(item.reload).to have_attributes(status: 'skipped', error: include('cancelada'))
    end

    it 'records a Stripe failure without stopping the others' do
      other_account = create(:account, email_contact: 'b@clinica.com.br')
      other = adjustment.items.create!(account: other_account, stripe_subscription_id: 'sub_2', stripe_subscription_item_id: 'si_2',
                                       old_amount: 50_000, new_amount: 55_000, status: :notified)
      allow(client).to receive(:retrieve_subscription).with('sub_2').and_raise(Integrations::Stripe::Client::InvalidRequest, 'No such subscription')

      run_on('2027-02-01 07:00 -03:00')

      expect(other.reload).to have_attributes(status: 'failed', error: 'No such subscription')
      expect(item.reload).to be_status_applied
    end
  end
end
