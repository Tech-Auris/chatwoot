# The flows a patient's message starts (Início "Contato inicia atendimento" or
# "Palavra-chave"). Every matching flow starts, like the Automations; only one
# can take over the conversation (Flows::StartService). "Inicia atendimento" is
# the conversation's first message from the contact or the message that reopens
# a resolved conversation. A flow already running on the conversation is not
# started again.
class Flows::TriggerMatcher
  MESSAGE_TRIGGERS = %w[conversation_started keyword].freeze

  def initialize(conversation, message)
    @conversation = conversation
    @message = message
  end

  def matches
    running = @conversation.flow_executions.unfinished.pluck(:flow_id)
    candidates.reject { |flow| running.include?(flow.id) }.select { |flow| matches?(flow) }.sort_by { |flow| [flow.activated_at.to_i, flow.id] }
  end

  private

  def candidates
    @conversation.account.flows.live.where.not(published_version_id: nil).includes(:published_version).to_a
                 .select { |flow| MESSAGE_TRIGGERS.include?(trigger(flow)['type']) }
  end

  def trigger(flow)
    flow.published_version.trigger || {}
  end

  def matches?(flow)
    trigger = trigger(flow)
    type_matches?(trigger) && inbox_matches?(trigger) && audience_matches?(trigger) && !excluded?(trigger['exclude'] || {}) &&
      cooldown_ok?(flow, trigger)
  end

  def type_matches?(trigger)
    return attendance_start? if trigger['type'] == 'conversation_started'
    return false if trigger['keyword_scope'] != 'any' && !attendance_start?

    Flows::Text.keyword_match?(@message.content, trigger['keywords'], match: trigger['keyword_match'])
  end

  def attendance_start?
    return @attendance_start if defined?(@attendance_start)

    @attendance_start = @message.reopened_conversation? ||
                        !@conversation.messages.incoming.exists?(private: false, id: ...@message.id)
  end

  def inbox_matches?(trigger)
    return @conversation.account.account_secretary&.version_for(@conversation.inbox).present? if trigger['inbox_scope'] == 'secretary'

    ids = Array(trigger['inbox_ids']).map(&:to_i)
    ids.empty? || ids.include?(@conversation.inbox_id)
  end

  def audience_matches?(trigger)
    return true if trigger['audience'].blank? || trigger['audience'] == 'all'

    new_contact = Flows::Audience.new(@conversation, before_message_id: @message.id).new_contact?
    trigger['audience'] == 'new' ? new_contact : !new_contact
  end

  def excluded?(exclude) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    label_titles = @conversation.account.labels.where(id: exclude['label_ids']).pluck(:title) if Array(exclude['label_ids']).any?
    return true if label_titles.present? && all_labels.intersect?(label_titles)
    return true if Array(exclude['funnel_stage_ids']).map(&:to_i).include?(@conversation.funnel_stage_id)
    return true if Array(exclude['pipeline_stage_ids']).any? &&
                   @conversation.contact.pipeline_entries.open_entries.exists?(pipeline_stage_id: exclude['pipeline_stage_ids'])

    exclude['human_assigned'].present? && @conversation.assignee_id.present? && @conversation.assignee_id != Conversation.ai_user_id
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def cooldown_ok?(flow, trigger)
    minutes = trigger['cooldown_minutes'].to_i
    return true unless minutes.positive?

    !FlowExecution.exists?(flow_id: flow.id, contact_id: @conversation.contact_id, started_at: minutes.minutes.ago..)
  end

  def all_labels
    @all_labels ||= @conversation.label_list + @conversation.contact.label_list
  end
end
