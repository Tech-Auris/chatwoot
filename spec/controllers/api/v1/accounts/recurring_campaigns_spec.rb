require 'rails_helper'

RSpec.describe 'Recurring campaigns API', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:audience) { create(:audience, account: account) }
  let(:rule) { { frequency: 'weekly', interval: 1, week_days: [1], end_type: 'never' } }
  let(:campaign) do
    create(:campaign, account: account, inbox: channel.inbox, audience: [{ 'type' => 'Audience', 'id' => audience.id }],
                      scheduled_at: 2.days.from_now, recurrence_rule: rule.stringify_keys)
  end
  let(:base_url) { "/api/v1/accounts/#{account.id}/campaigns" }

  def json
    JSON.parse(response.body, symbolize_names: true)
  end

  it 'creates a recurring campaign for a saved audience, with its next send' do
    post base_url, headers: administrator.create_new_auth_token, as: :json,
                   params: { campaign: { title: 'Reativação', message: 'Oi', inbox_id: channel.inbox.id, scheduled_at: 2.days.from_now.iso8601,
                                         audience: [{ type: 'Audience', id: audience.id }], resend_after_days: 15,
                                         template_params: { name: 'promo', language: 'pt_BR' }, recurrence_rule: rule } }

    expect(response).to have_http_status(:success)
    expect(json).to include(recurring: true, recurrence_status: 'active', resend_after_days: 15)
    expect(json[:next_run_at]).to be_present
  end

  it 'lists the recurring campaign, but not its runs' do
    run = create(:campaign, account: account, inbox: channel.inbox, parent_campaign: campaign)

    get base_url, headers: administrator.create_new_auth_token, as: :json

    expect(json.pluck(:id)).to include(campaign.display_id)
    expect(json.pluck(:id)).not_to include(run.reload.display_id)
  end

  it 'pauses, resumes and ends' do
    post "#{base_url}/#{campaign.display_id}/pause", headers: administrator.create_new_auth_token, as: :json
    expect(campaign.reload).to be_recurrence_paused

    post "#{base_url}/#{campaign.display_id}/resume", headers: administrator.create_new_auth_token, as: :json
    expect(campaign.reload).to be_recurrence_active
    expect(campaign.next_run_at).to be > Time.current

    post "#{base_url}/#{campaign.display_id}/end", headers: administrator.create_new_auth_token, as: :json
    expect(campaign.reload).to be_recurrence_ended
    expect(campaign.next_run_at).to be_nil

    post "#{base_url}/#{campaign.display_id}/resume", headers: administrator.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(campaign.reload).to be_recurrence_ended
  end

  it 'lists the runs with their counters' do
    run = create(:campaign, account: account, inbox: channel.inbox, parent_campaign: campaign, scheduled_at: 1.hour.ago)
    run.update_columns(campaign_status: :completed, audience: [{ 'type' => 'Contact', 'id' => 1 }], # rubocop:disable Rails/SkipsModelValidations
                       skipped_recent_count: 2, skipped_opt_out_count: 1)
    skipped = create(:campaign, account: account, inbox: channel.inbox, parent_campaign: campaign, scheduled_at: 1.week.ago,
                                campaign_status: :completed, skipped_reason: 'template_blocked')

    get "#{base_url}/#{campaign.display_id}/runs", headers: administrator.create_new_auth_token, as: :json

    expect(json[:payload].first).to include(id: run.reload.display_id, audience_count: 3, skipped_recent_count: 2, skipped_opt_out_count: 1,
                                            sent_count: 0, replies_count: 0)
    expect(json[:payload].last).to include(id: skipped.reload.display_id, skipped_reason: 'template_blocked')
  end

  it 'refuses agents' do
    post "#{base_url}/#{campaign.display_id}/pause", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(campaign.reload).to be_recurrence_active
  end
end
