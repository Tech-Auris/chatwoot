# Turns each recurring campaign whose date has come into its run for that
# date (see Campaigns::CreateRecurringRunService). The row lock with SKIP
# LOCKED keeps two workers from creating the same run twice.
class Campaigns::TriggerRecurringCampaignsJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Campaign.recurring_due.pluck(:id).each do |campaign_id|
      Campaign.transaction do
        campaign = Campaign.recurring_due.lock('FOR UPDATE SKIP LOCKED').find_by(id: campaign_id)
        Campaigns::CreateRecurringRunService.new(campaign: campaign).perform if campaign
      end
    end
  end
end
