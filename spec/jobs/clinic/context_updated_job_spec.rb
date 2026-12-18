require 'rails_helper'

RSpec.describe Clinic::ContextUpdatedJob do
  let(:account) { create(:account, internal_onboarding_migrated: true, guid: 'clinic-guid') }
  let(:url) { 'https://n8n.example.com/webhook/clinic-context' }

  before do
    InstallationConfig.where(name: described_class::URL_CONFIG).first_or_create!(value: url)
    InstallationConfig.where(name: described_class::SECRET_CONFIG).first_or_create!(value: 'shh')
  end

  # Webhooks::Trigger signs it (X-Chatwoot-Timestamp + X-Chatwoot-Signature), as it does for the secretary.
  it 'sends clinic_context.updated through the signed webhook delivery, with the configured secret' do
    expect { described_class.perform_now(account.id) }.to have_enqueued_job(WebhookJob).with(
      url,
      hash_including(event: 'clinic_context.updated', account: { id: account.id, guid: 'clinic-guid', name: account.name }),
      :account_webhook, secret: 'shh', delivery_id: kind_of(String)
    )
  end

  it 'sends nothing for an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    expect { described_class.perform_now(account.id) }.not_to have_enqueued_job(WebhookJob)
  end

  it 'sends nothing without a URL' do
    InstallationConfig.find_by(name: described_class::URL_CONFIG).update!(value: '')
    GlobalConfig.clear_cache

    expect { described_class.perform_now(account.id) }.not_to have_enqueued_job(WebhookJob)
  end
end
