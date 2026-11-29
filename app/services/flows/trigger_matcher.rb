# Picks the flow a patient's message starts, if any (bloco Início):
#   1. Palavra-chave beats "Contato inicia atendimento";
#   2. a clinic flow beats the default "Atendimento" with the same trigger;
#   3. among clinic flows, the one activated first.
# "Inicia atendimento" is the conversation's first message from the contact or
# the message that reopens a resolved conversation. With `preempt: true` (the
# conversation is parked on the Secretária) only keyword flows that listen to
# any message are considered.
class Flows::TriggerMatcher
  def initialize(conversation, message, preempt: false)
    @conversation = conversation
    @message = message
    @preempt = preempt
  end

  def match
    candidates.select { |flow| matches?(flow) }
              .min_by { |flow| [keyword?(flow) ? 0 : 1, flow.system? ? 1 : 0, flow.activated_at.to_i, flow.id] }
  end

  private

  def candidates
    @conversation.account.flows.live.where.not(published_version_id: nil).includes(:published_version).to_a
  end

  def trigger(flow)
    flow.published_version.trigger || {}
  end

  def keyword?(flow)
    trigger(flow)['type'] == 'keyword'
  end

  def matches?(flow) # rubocop:disable Metrics/CyclomaticComplexity
    trigger = trigger(flow)
    return false unless type_matches?(trigger)

    inbox_matches?(trigger) && audience_matches?(trigger) && !excluded?(trigger['exclude'] || {}) &&
      cooldown_ok?(flow, trigger) && (!flow.testing? || test_contact?)
  end # rubocop:enable Metrics/CyclomaticComplexity

  def type_matches?(trigger) # rubocop:disable Metrics/CyclomaticComplexity
    case trigger['type']
    when 'conversation_started' then !@preempt && attendance_start?
    when 'keyword'
      return false if @preempt && trigger['keyword_scope'] != 'any'
      return false if trigger['keyword_scope'] != 'any' && !attendance_start?

      Flows::Text.keyword_match?(@message.content, trigger['keywords'], match: trigger['keyword_match'])
    else false
    end
  end # rubocop:enable Metrics/CyclomaticComplexity

  def attendance_start?
    return @attendance_start if defined?(@attendance_start)

    @attendance_start = @message.reopened_conversation? ||
                        !@conversation.messages.incoming.exists?(private: false, id: ...@message.id)
  end

  def inbox_matches?(trigger)
    return @conversation.account.account_secretary&.version_for(@conversation.inbox).present? if trigger['inbox_scope'] == 'secretary'

    Array(trigger['inbox_ids']).map(&:to_i).include?(@conversation.inbox_id)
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

  def test_contact?
    all_labels.include?(Flow::TEST_LABEL)
  end

  def all_labels
    @all_labels ||= @conversation.label_list + @conversation.contact.label_list
  end
end
