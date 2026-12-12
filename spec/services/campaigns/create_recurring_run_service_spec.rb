require 'rails_helper'

RSpec.describe Campaigns::CreateRecurringRunService do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:audience) { create(:audience, account: account) }
  let(:template_params) { { 'name' => 'promo', 'language' => 'pt_BR', 'processed_params' => {} } }
  let(:rule) { { 'frequency' => 'weekly', 'interval' => 1, 'week_days' => [1], 'end_type' => 'never' } }
  # Monday 2026-12-07 09:00 in Brasília.
  let(:first_send) { Time.find_zone('America/Sao_Paulo').local(2026, 12, 7, 9, 0) }
  let!(:campaign) do
    with_template
    travel_to(first_send - 1.day) do
      create(:campaign, account: account, inbox: channel.inbox, title: 'Reativação', template_params: template_params,
                        audience: [{ 'type' => 'Audience', 'id' => audience.id }], scheduled_at: first_send,
                        recurrence_rule: rule, cadence_seconds: 30, conversation_label: 'reativacao')
    end
  end

  def with_template(status: 'APPROVED', quality: nil)
    channel.message_templates = [{ 'name' => 'promo', 'language' => 'pt_BR', 'status' => status,
                                   'quality_score' => quality && { 'score' => quality } }]
    channel.save!(validate: false)
  end

  it 'creates the run of the date, copied from the campaign, and moves to the next date' do
    travel_to(first_send + 1.minute) { described_class.new(campaign: campaign).perform }

    run = campaign.runs.sole
    expect(run).to have_attributes(scheduled_at: first_send, campaign_type: 'one_off', campaign_status: 'active',
                                   inbox_id: channel.inbox.id, template_params: template_params, cadence_seconds: 30,
                                   conversation_label: 'reativacao', audience: [{ 'type' => 'Audience', 'id' => audience.id }])
    expect(campaign.reload.next_run_at).to eq(first_send + 7.days)
    expect(campaign).to be_recurrence_active
  end

  it 'skips the date with the reason when the template was paused, and keeps going' do
    with_template(status: 'PAUSED')

    travel_to(first_send + 1.minute) { described_class.new(campaign: campaign.reload).perform }

    expect(campaign.runs.sole).to have_attributes(campaign_status: 'completed', skipped_reason: 'template_blocked')
    expect(campaign.reload.next_run_at).to eq(first_send + 7.days)
  end

  it 'ends after the number of sends the rule asks for' do
    travel_to(first_send - 1.day) { campaign.update!(recurrence_rule: rule.merge('end_type' => 'after_count', 'end_count' => 2)) }

    travel_to(first_send + 1.minute) { described_class.new(campaign: campaign).perform }
    expect(campaign.reload).to be_recurrence_active

    travel_to(first_send + 7.days + 1.minute) { described_class.new(campaign: campaign).perform }
    expect(campaign.reload).to be_recurrence_ended
    expect(campaign.next_run_at).to be_nil
    expect(campaign.runs.count).to eq(2)
  end

  it 'ends after the end date' do
    travel_to(first_send - 1.day) { campaign.update!(recurrence_rule: rule.merge('end_type' => 'on_date', 'end_date' => '2026-12-10')) }

    travel_to(first_send + 1.minute) { described_class.new(campaign: campaign).perform }

    expect(campaign.reload).to be_recurrence_ended
  end

  it 'works the dates out in Brasília for a send late in the evening' do
    late = Time.find_zone('America/Sao_Paulo').local(2026, 12, 7, 21, 30)
    travel_to(first_send - 1.day) { campaign.update!(scheduled_at: late) }

    travel_to(late + 1.minute) { described_class.new(campaign: campaign).perform }

    next_run = campaign.reload.next_run_at.in_time_zone('America/Sao_Paulo')
    expect([next_run.to_date, next_run.hour, next_run.min]).to eq([Date.new(2026, 12, 14), 21, 30])
  end

  it 'sends a daily campaign again on the next day, at the same time in Brasília' do
    travel_to(first_send - 1.day) do
      campaign.update!(recurrence_rule: { 'frequency' => 'daily', 'interval' => 1, 'end_type' => 'never' },
                       scheduled_at: Time.find_zone('America/Sao_Paulo').local(2026, 12, 7, 21, 30))
    end

    travel_to(campaign.next_run_at + 1.minute) { described_class.new(campaign: campaign).perform }

    next_run = campaign.reload.next_run_at.in_time_zone('America/Sao_Paulo')
    expect([next_run.to_date, next_run.hour, next_run.min]).to eq([Date.new(2026, 12, 8), 21, 30])
  end
end
