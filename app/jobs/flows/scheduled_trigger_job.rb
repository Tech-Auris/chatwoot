# Início "Agendado": every 5 minutes, runs each scheduled flow whose time of
# day (account timezone, on the chosen weekdays) passed since its last run:
# once in all ("Uma execução só", Flows::RunMode), or once per contact of its audience: contacts with one of the labels (on the
# contact or a conversation), contacts
# whose conversation is on one of the Agendamento stages, or on one of the
# clinic pipeline stages. A run missed by more than CATCH_UP is skipped.
class Flows::ScheduledTriggerJob < ApplicationJob
  queue_as :scheduled_jobs

  CATCH_UP = 1.hour
  MAX_CONTACTS = 5000

  def perform
    Flow.live.where.not(published_version_id: nil).includes(:account, :published_version).find_each do |flow|
      next unless flow.account.feature_flow_builder? && flow.published_version.trigger['type'] == 'scheduled'

      run_at = due_time(flow)
      next if run_at.nil?

      flow.update_columns(last_scheduled_at: run_at) # rubocop:disable Rails/SkipsModelValidations
      next start_once(flow) if Flows::RunMode.once?(flow.published_version.trigger)

      contacts(flow).each { |contact| start(flow, contact) }
    end
  end

  private

  def due_time(flow) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    schedule = flow.published_version.trigger['schedule'] || {}
    zone = flow.account.reporting_timezone.presence || 'America/Sao_Paulo'
    now = Time.current.in_time_zone(zone)
    hour, min = schedule['time'].to_s.split(':').map(&:to_i)
    run_at = now.change(hour: hour.to_i, min: min.to_i)
    return unless Array(schedule['days']).map(&:to_i).include?(now.wday)
    return unless run_at <= now && run_at > now - CATCH_UP
    return if flow.last_scheduled_at.present? && flow.last_scheduled_at >= run_at

    run_at
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def contacts(flow) # rubocop:disable Metrics/AbcSize
    schedule = flow.published_version.trigger['schedule'] || {}
    account = flow.account
    ids = Set.new
    titles = account.labels.where(id: schedule['label_ids']).pluck(:title)
    if titles.any?
      ids.merge(account.contacts.tagged_with(titles, on: :labels, any: true).limit(MAX_CONTACTS).pluck(:id))
      ids.merge(account.conversations.tagged_with(titles, on: :labels, any: true).limit(MAX_CONTACTS).pluck(:contact_id))
    end
    if Array(schedule['funnel_stage_ids']).any?
      ids.merge(account.conversations.where(funnel_stage_id: schedule['funnel_stage_ids']).limit(MAX_CONTACTS).pluck(:contact_id))
    end
    if Array(schedule['pipeline_stage_ids']).any?
      ids.merge(PipelineEntry.open_entries.where(pipeline_stage_id: schedule['pipeline_stage_ids']).limit(MAX_CONTACTS).pluck(:contact_id))
    end
    account.contacts.where(id: ids.first(MAX_CONTACTS)).includes(:conversations)
  end # rubocop:enable Metrics/AbcSize

  # "Uma execução só": one run for the whole list, unless the last one is still going.
  def start_once(flow)
    return if flow.executions.unfinished.exists?

    Flows::StartService.new(flow: flow, started_by: :trigger).perform
  end

  def start(flow, contact)
    conversation = contact.conversations.max_by { |c| [c.last_activity_at.to_i, c.id] }
    Flows::StartService.new(flow: flow, conversation: conversation, contact: contact, started_by: :trigger).perform
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: flow.account).capture_exception
  end
end
