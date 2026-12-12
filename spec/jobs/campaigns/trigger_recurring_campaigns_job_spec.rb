require 'rails_helper'

RSpec.describe Campaigns::TriggerRecurringCampaignsJob do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:audience) { create(:audience, account: account) }
  let(:rule) { { 'frequency' => 'weekly', 'interval' => 1, 'week_days' => [1], 'end_type' => 'never' } }
  let(:first_send) { Time.find_zone('America/Sao_Paulo').local(2026, 12, 7, 9, 0) }
  let!(:campaign) do
    travel_to(first_send - 1.day) do
      create(:campaign, account: account, inbox: channel.inbox, audience: [{ 'type' => 'Audience', 'id' => audience.id }],
                        scheduled_at: first_send, recurrence_rule: rule)
    end
  end

  it 'creates one run when the date comes, even when it runs twice' do
    travel_to(first_send + 2.minutes) do
      described_class.perform_now
      described_class.perform_now
    end

    expect(campaign.runs.count).to eq(1)
  end

  it 'does nothing before the date, or while paused' do
    travel_to(first_send - 1.minute) { described_class.perform_now }
    expect(campaign.runs.count).to eq(0)

    campaign.recurrence_paused!
    travel_to(first_send + 2.minutes) { described_class.perform_now }
    expect(campaign.runs.count).to eq(0)
  end

  it 'is never sent by itself, only its runs are' do
    travel_to(first_send + 2.minutes) do
      described_class.perform_now
      TriggerScheduledItemsJob.perform_now
    end

    triggered = enqueued_jobs.select { |job| job['job_class'] == 'Campaigns::TriggerOneoffCampaignJob' }
    expect(triggered.map { |job| job['arguments'].first['_aj_globalid'] }).to eq([campaign.runs.sole.to_global_id.to_s])
  end
end
