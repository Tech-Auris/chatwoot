# One date of a recurring campaign: a one-off child campaign ("run") copied
# from it, scheduled for that date, which TriggerScheduledItemsJob then sends
# like any other campaign — freezing the saved audience at that moment,
# leaving out the marketing opt-outs and whoever got a run in the last
# `resend_after_days` (Whatsapp::OneoffCampaignService).
#
# A template that Meta paused, disabled or rated Low by then skips that date
# only: the run is recorded as completed with the reason, and the campaign
# moves on to the next date.
class Campaigns::CreateRecurringRunService
  COPIED_ATTRIBUTES = %w[account_id inbox_id sender_id message template_params cadence_seconds conversation_label audience].freeze

  pattr_initialize [:campaign!]

  def perform
    run_at = campaign.next_run_at
    create_run(run_at)
    advance_after(run_at)
  end

  private

  def create_run(run_at)
    attributes = campaign.attributes.slice(*COPIED_ATTRIBUTES).merge(title: run_title(run_at), scheduled_at: run_at)
    return create_skipped_run(attributes, 'template_blocked') if campaign.template_blocked?

    campaign.runs.create!(attributes)
  rescue ActiveRecord::RecordInvalid => e
    create_skipped_run(attributes, e.record.errors.full_messages.to_sentence)
  end

  def create_skipped_run(attributes, reason)
    campaign.runs.create!(attributes.merge(campaign_status: :completed, skipped_reason: reason, audience: []))
  end

  def run_title(run_at)
    "#{campaign.title} · #{I18n.l(run_at.in_time_zone(campaign.account.local_time_zone).to_date)}"
  end

  def advance_after(run_at)
    next_run_at = campaign.upcoming_run_at(after: [run_at, Time.current].max)
    attributes = { next_run_at: next_run_at }
    attributes[:recurrence_status] = :ended if next_run_at.nil?
    campaign.update_columns(attributes.merge(updated_at: Time.current)) # rubocop:disable Rails/SkipsModelValidations
  end
end
