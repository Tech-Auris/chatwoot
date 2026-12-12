class Whatsapp::TemplateAnalyticsService
  # Derives the usage funnel of every template an inbox sent from our own
  # `messages` table — no extra Meta call. Every template send goes through
  # SendOnWhatsappService, which stores `additional_attributes.template_params.
  # {name,language}` on the message, so we can group and count locally.
  #
  # One pass over the inbox's template sends in the period, grouped by
  # template, language, status and "accepted by Meta", returns the funnel of
  # all templates at once; the analytics of a single template is cut from it
  # (`entry_for`). Asking per template ran 4 queries each and, called for 25
  # templates in parallel, took ~14 s per request.
  #
  # Funnel semantics (see Whatsapp::Providers::BaseService#handle_error and
  # SendOnWhatsappService#send_template_message for where these transitions
  # get written):
  # - sent               → every attempt, regardless of outcome
  # - failed_sync        → Meta rejected the request synchronously
  #                        (status=failed, source_id nil)
  # - accepted_by_meta   → Meta returned a wamid (source_id present).
  #                        Includes messages that later failed post-accept.
  # - delivered          → Meta status webhook flipped it to delivered/read
  # - read               → subset of delivered where read receipt arrived
  # - failed_after_accept → Meta accepted but a later status webhook flipped
  #                        it to failed (undeliverable, number invalid, etc.)
  # `failure_reasons` lists the most frequent errors among the failed ones.
  ALLOWED_PERIODS = { '7d' => 7, '30d' => 30, '90d' => 90 }.freeze
  FAILURE_REASONS_LIMIT = 3

  NAME_SQL = Arel.sql("messages.additional_attributes -> 'template_params' ->> 'name'")
  LANGUAGE_SQL = Arel.sql("LOWER(messages.additional_attributes -> 'template_params' ->> 'language')")
  ACCEPTED_SQL = Arel.sql('messages.source_id IS NOT NULL')
  # The error is only read on failed rows: it sits in the `content_attributes`
  # json column and has to be parsed for each row it is read from.
  ERROR_SQL = Arel.sql("CASE WHEN messages.status = #{Message.statuses[:failed]} THEN #{Messages::FailureReasons::ERROR_SQL} END")
  # Written as literal SQL, not binds, so the partial index drafted for these
  # rows (messages (inbox_id, created_at) WHERE <this>) also matches generic
  # prepared-statement plans.
  TEMPLATE_SENDS_SQL = Arel.sql(
    "messages.message_type = #{Message.message_types[:outgoing]} AND (messages.additional_attributes -> 'template_params') IS NOT NULL"
  )

  def self.period_key(period)
    ALLOWED_PERIODS.key?(period) ? period : '30d'
  end

  # The entry of one template in a (JSON, string-keyed) `call` result, or a
  # zeroed one when the template sent nothing in the period.
  def self.entry_for(analytics, name, language)
    language = language&.downcase
    entry = analytics['templates'].find { |t| t['name'] == name && t['language'] == language }
    entry || { 'name' => name, 'language' => language, 'funnel' => empty_funnel.stringify_keys, 'failure_reasons' => [] }
  end

  def self.empty_funnel
    { sent: 0, accepted_by_meta: 0, failed_sync: 0, delivered: 0, read: 0, failed_after_accept: 0 }
  end

  def initialize(inbox:, period: '30d')
    @inbox = inbox
    @period_key = self.class.period_key(period)
  end

  def call
    {
      period: @period_key,
      period_days: ALLOWED_PERIODS[@period_key],
      templates: grouped_counts.group_by { |(name, language), _count| [name, language] }.map { |key, rows| entry(*key, rows) }
    }
  end

  private

  # { [name, language, status, accepted, error] => count }
  def grouped_counts
    Message.where(inbox_id: @inbox.id)
           .where(TEMPLATE_SENDS_SQL)
           .where(created_at: ALLOWED_PERIODS[@period_key].days.ago..)
           .reorder(nil)
           .group(NAME_SQL, LANGUAGE_SQL, :status, ACCEPTED_SQL, ERROR_SQL)
           .count
  end

  def entry(name, language, rows)
    funnel = self.class.empty_funnel
    errors = Hash.new(0)
    rows.each do |(_name, _language, status, accepted, error), count|
      add_to_funnel(funnel, status, accepted, count)
      errors[error] += count if status == 'failed'
    end

    { name: name, language: language, funnel: funnel, failure_reasons: failure_reasons(errors) }
  end

  def add_to_funnel(funnel, status, accepted, count)
    funnel[:sent] += count
    accepted ? funnel[:accepted_by_meta] += count : funnel[:failed_sync] += count
    funnel[:delivered] += count if %w[delivered read].include?(status)
    funnel[:read] += count if status == 'read'
    funnel[:failed_after_accept] += count if status == 'failed' && accepted
  end

  def failure_reasons(errors)
    errors.map { |error, count| { error: error, count: count } }.sort_by { |reason| -reason[:count] }.first(FAILURE_REASONS_LIMIT)
  end
end
