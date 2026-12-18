# The contacts of a dynamic audience, worked out from its rule.
#
# A contact belongs when ANY of its conversations meets the rule inside the
# window (on when the conversation was created), and none of its conversations
# meets the exclusion. The rule and the exclusion use the conversation
# filter's payload, so they read labels, funnel stage, loss reason, origin,
# inbox, agent and status exactly as the advanced filter does — over the whole
# account, not just the inboxes of whoever built the audience.
class Audiences::Resolver
  # The rule fields an audience accepts; anything else in a payload is left
  # out and reported back (see #ignored_conditions).
  SUPPORTED_KEYS = %w[labels funnel_stage_id pipeline_stage_id loss_reason_id origem inbox_id assignee_id status last_activity_days_gt
                      patient_birthday].freeze
  # "Sem atividade há mais de X dias": the conversation's last activity is
  # older than X days. The filter has no such field, so it is applied here, on
  # top of (AND) the other conditions.
  INACTIVITY_KEY = 'last_activity_days_gt'.freeze
  # Conditions on the contact rather than on its conversations ("Aniversário
  # do paciente é hoje"). In the rule they hold together (AND) with the
  # conversation conditions; in the exclusion each one leaves the contact out
  # on its own (OR), as the form chains them.
  CONTACT_KEYS = %w[patient_birthday].freeze

  attr_reader :ignored_conditions, :rule, :exclusion

  def initialize(account:, rule: [], exclusion: [], window: { 'type' => 'all' })
    @account = account
    @window = (window || {}).with_indifferent_access
    @ignored_conditions = []
    @rule = supported(rule)
    @exclusion = supported(exclusion)
  end

  def contacts
    contact_rule, conversation_rule = split(@rule)
    scope = @account.contacts.where(id: within_window(conversations_for(conversation_rule)).select(:contact_id))
    scope = contact_rule.reduce(scope) { |relation, condition| relation.where(id: contact_ids_for(condition)) }
    excluded(scope)
  end

  def count
    contacts.count
  end

  # The conversations that bring a contact in (the rule inside the window),
  # or nil when any conversation of the contact would do (no conversation
  # condition and no window).
  def matching_conversations
    _contact_rule, conversation_rule = split(@rule)
    return if conversation_rule.empty? && @window[:type].in?([nil, 'all'])

    within_window(conversations_for(conversation_rule))
  end

  private

  def excluded(scope)
    contact_exclusion, conversation_exclusion = split(@exclusion)
    scope = scope.where.not(id: conversations_for(conversation_exclusion).select(:contact_id)) if conversation_exclusion.any?
    contact_exclusion.reduce(scope) { |relation, condition| relation.where.not(id: contact_ids_for(condition)) }
  end

  def split(conditions)
    conditions.partition { |condition| CONTACT_KEYS.include?(condition[:attribute_key]) }
  end

  # patient_birthday = today: the contacts whose linked patient has a birthday
  # today, in the account's time zone.
  def contact_ids_for(_condition)
    today = Time.current.in_time_zone(@account.local_time_zone).to_date
    Patient.where(account_id: @account.id).where.not(contact_id: nil).birthday_on(today).select(:contact_id)
  end

  def conversations_for(conditions)
    inactivity, filters = conditions.partition { |condition| condition[:attribute_key] == INACTIVITY_KEY }
    filters.last[:query_operator] = nil if filters.any?
    relation = filters.empty? ? @account.conversations : Audiences::ConversationQuery.new(@account, filters).relation
    inactivity.reduce(relation) do |scope, condition|
      scope.where(conversations: { last_activity_at: ...Array(condition[:values]).first.to_i.days.ago })
    end
  end

  def within_window(conversations)
    case @window[:type]
    when 'last_days'
      conversations.where(conversations: { created_at: @window[:days].to_i.days.ago.. })
    when 'range'
      conversations.where(conversations: { created_at: Date.parse(@window[:from]).beginning_of_day..Date.parse(@window[:to]).end_of_day })
    else
      conversations
    end
  end

  # Unsupported conditions are dropped and the chain re-closed: the last
  # condition must not carry an AND/OR pointing at nothing.
  def supported(conditions)
    kept = Array(conditions).map { |condition| condition.to_h.with_indifferent_access }.select do |condition|
      next true if SUPPORTED_KEYS.include?(condition[:attribute_key])

      @ignored_conditions << condition[:attribute_key]
      false
    end
    kept.last[:query_operator] = nil if kept.any?
    kept
  end
end
