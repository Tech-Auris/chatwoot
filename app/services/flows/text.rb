# Text helpers shared by the blocks: normalized comparison (no case, accents or
# surrounding spaces) and Liquid rendering with the same drops as messages,
# plus `appointment`, the flow's answers, the account's `vars` and Flows::LiquidFilters, in the
# account's time zone.
module Flows::Text
  module_function

  def normalize(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  def keyword_match?(text, keywords, match: 'equals')
    normalized = normalize(text)
    return false if normalized.blank?

    Array(keywords).map { |keyword| normalize(keyword) }.compact_blank.any? do |keyword|
      match == 'contains' ? normalized.match?(/\b#{Regexp.escape(keyword)}\b/) : normalized == keyword
    end
  end

  # `assigns`: extra variables, like the Webhook's `lote` when it sends a Público in batches.
  def render(template, execution, assigns = {})
    return template.to_s if template.blank? || !template.to_s.match?(/{{|{%/)

    Time.use_zone(time_zone(execution.account)) do
      Liquid::Template.parse(template.to_s).render(drops(execution).merge('vars' => vars(execution.account)).merge(assigns),
                                                   filters: [Flows::LiquidFilters])
    end
  rescue Liquid::Error
    template.to_s
  end

  # The account's "Variáveis" ({{vars.<key>}}), read-only for the flows.
  def vars(account)
    account.flow_variables.pluck(:key, :value).to_h
  end

  def time_zone(account)
    ActiveSupport::TimeZone[account.reporting_timezone.to_s] || ActiveSupport::TimeZone['America/Sao_Paulo']
  end

  def drops(execution)
    conversation = execution.conversation
    if conversation.nil?
      return { 'contact' => ContactDrop.new(execution.contact), 'trigger' => execution.context['trigger'] || {},
               'total' => execution.context.dig('audience', 'total') }
    end

    {
      'contact' => ContactDrop.new(conversation.contact),
      'agent' => UserDrop.new(conversation.assignee),
      'conversation' => ConversationDrop.new(conversation),
      'inbox' => InboxDrop.new(conversation.inbox),
      'account' => AccountDrop.new(conversation.account),
      'appointment' => AppointmentDrop.new(conversation),
      'flow' => { 'answers' => execution.answers },
      'trigger' => execution.context['trigger'] || {}
    }
  end
end
