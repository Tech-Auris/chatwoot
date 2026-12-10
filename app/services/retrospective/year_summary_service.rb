# The "Retrospectiva" numbers of one clinic between `from` and `to`: the KPI
# slides that are good enough to show, in slide order. A KPI below its minimum
# is dropped and the next reserve takes its place; with fewer than
# MIN_SLIDES good ones the result has no slides (the clinic doesn't see it).
# Only absolute, positive counts — no rates, percentages or comparisons.
class Retrospective::YearSummaryService
  SECONDS_SAVED_PER_AI_MESSAGE = 120
  WORKDAY_HOURS = 8
  MAX_SLIDES = 6
  MIN_SLIDES = 3
  # Inbox without business hours: closed from 19:00 to 08:00 and on weekends.
  DEFAULT_OPEN_MINUTE = 8 * 60
  DEFAULT_CLOSE_MINUTE = 19 * 60
  # "Latest" conversation of the night: the day is taken to start at 05:00.
  NIGHT_ENDS_MINUTE = 5 * 60

  KPIS = %w[ai_conversations hours_saved appointments after_hours reengaged response_time].freeze
  RESERVES = %w[new_contacts attended_appointments scheduled_sends].freeze
  MINIMUMS = {
    'ai_conversations' => 100, 'hours_saved' => 20, 'appointments' => 20, 'after_hours' => 30, 'reengaged' => 10,
    'new_contacts' => 20, 'attended_appointments' => 20, 'scheduled_sends' => 20
  }.freeze
  MAX_RESPONSE_SECONDS = 60

  def initialize(account:, from:, to:)
    @account = account
    @from = from
    @to = to
    @time_zone = account.local_time_zone
  end

  def perform
    slides = (KPIS + RESERVES).lazy.filter_map { |key| slide(key) }.first(MAX_SLIDES)
    slides = [] if slides.size < MIN_SLIDES
    { 'from' => @from.iso8601, 'to' => @to.iso8601, 'computed_at' => Time.current.iso8601, 'slides' => slides }
  end

  private

  def slide(key)
    data = send(key)
    return if data.nil? || data['value'].nil?
    return if key == 'response_time' ? data['value'] > MAX_RESPONSE_SECONDS : data['value'] < MINIMUMS.fetch(key)

    { 'key' => key }.merge(data)
  end

  def range
    @from..@to
  end

  def ai_user_id
    @ai_user_id ||= Conversation.ai_user_id
  end

  def ai_messages
    Message.where(account_id: @account.id, sender_type: 'User', sender_id: ai_user_id, message_type: :outgoing, created_at: range)
  end

  def ai_messages_count
    @ai_messages_count ||= ai_messages.count
  end

  def ai_conversations
    return if ai_user_id.nil?

    { 'value' => ai_messages.distinct.count(:conversation_id), 'chip' => { 'messages' => ai_messages_count } }
  end

  def hours_saved
    return if ai_user_id.nil?

    hours = ai_messages_count * SECONDS_SAVED_PER_AI_MESSAGE / 3600
    { 'value' => hours, 'days' => hours / WORKDAY_HOURS }
  end

  def appointments
    scope = @account.appointments.where(created_at: range).where.not(status: :canceled)
    month, count = scope.group(Arel.sql("to_char(#{local('appointments.created_at')}, 'YYYY-MM')"))
                        .order(Arel.sql('count_all DESC')).limit(1).count.first
    { 'value' => scope.count, 'chip' => month && { 'month' => month, 'count' => count } }
  end

  def after_hours
    return if ai_user_id.nil?

    scope = ai_messages.where(closed_inbox_hours_sql)
    { 'value' => scope.distinct.count(:conversation_id), 'chip' => latest_after_hours_chip(scope) }
  end

  def latest_after_hours_chip(scope)
    created_at = scope.reorder(Arel.sql("(#{minute_of_day(local('messages.created_at'))} + 1440 - #{NIGHT_ENDS_MINUTE}) % 1440 DESC"))
                      .pick(:created_at)
    created_at && { 'at' => created_at.in_time_zone(@time_zone).strftime('%Y-%m-%dT%H:%M') }
  end

  def reengaged
    follow_ups = FollowUp.where(account_id: @account.id, created_at: range)
    { 'value' => follow_ups.outcome_reengaged.count, 'chip' => { 'sent' => follow_ups.delivery_sent.count } }
  end

  def response_time
    return if ai_user_id.nil?

    median = ReportingEvent.where(account_id: @account.id, name: 'first_response', user_id: ai_user_id, created_at: range)
                           .pick(Arel.sql('percentile_cont(0.5) WITHIN GROUP (ORDER BY value)'))
    return if median.nil?

    { 'value' => median.round, 'chip' => busiest_day_chip }
  end

  def busiest_day_chip
    day, count = @account.conversations.where(created_at: range)
                         .group(Arel.sql("to_char(#{local('conversations.created_at')}, 'YYYY-MM-DD')"))
                         .order(Arel.sql('count_all DESC')).limit(1).count.first
    day && { 'date' => day, 'count' => count }
  end

  def new_contacts
    { 'value' => @account.contacts.where(created_at: range).count }
  end

  def attended_appointments
    { 'value' => @account.appointments.attended.where(scheduled_for: range).count }
  end

  def scheduled_sends
    scheduled = ScheduledMessage.where(account_id: @account.id, status: :sent, scheduled_at: range).count
    campaign = Message.where(account_id: @account.id, message_type: :outgoing, created_at: range)
                      .where("messages.additional_attributes ->> 'campaign_id' IS NOT NULL").count
    { 'value' => scheduled + campaign }
  end

  # Messages sent while the inbox was closed: its own business hours (in the
  # inbox time zone) when enabled, otherwise the default hours in the account one.
  def closed_inbox_hours_sql
    conditions = @account.inboxes.includes(:working_hours).map do |inbox|
      "(messages.inbox_id = #{inbox.id.to_i} AND (#{inbox_closed_sql(inbox)}))"
    end
    conditions.presence&.join(' OR ') || 'FALSE'
  end

  def inbox_closed_sql(inbox)
    return default_closed_sql unless inbox.working_hours_enabled?

    dow, minute = local_dow_and_minute(inbox.timezone)
    days = inbox.working_hours.reject(&:open_all_day?).map do |hours|
      day = "#{dow} = #{hours.day_of_week.to_i}"
      next day if hours.closed_all_day?

      "(#{day} AND (#{minute} < #{minute_value(hours.open_hour, hours.open_minutes)} " \
        "OR #{minute} >= #{minute_value(hours.close_hour, hours.close_minutes)}))"
    end
    days.presence&.join(' OR ') || 'FALSE'
  end

  def default_closed_sql
    dow, minute = local_dow_and_minute(@time_zone)
    "#{dow} IN (0, 6) OR #{minute} < #{DEFAULT_OPEN_MINUTE} OR #{minute} >= #{DEFAULT_CLOSE_MINUTE}"
  end

  def minute_value(hour, minutes)
    (hour.to_i * 60) + minutes.to_i
  end

  def local_dow_and_minute(time_zone)
    local_time = local('messages.created_at', time_zone)
    ["EXTRACT(DOW FROM #{local_time})", minute_of_day(local_time)]
  end

  def minute_of_day(local_time)
    "(EXTRACT(HOUR FROM #{local_time}) * 60 + EXTRACT(MINUTE FROM #{local_time}))"
  end

  def local(column, time_zone = @time_zone)
    tz_name = ActiveSupport::TimeZone[time_zone].tzinfo.name
    "(#{column} AT TIME ZONE 'UTC' AT TIME ZONE #{ActiveRecord::Base.connection.quote(tz_name)})"
  end
end
