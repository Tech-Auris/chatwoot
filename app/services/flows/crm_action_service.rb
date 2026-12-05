# The "Ações" block (crm_action): runs every action the Automations have, in
# order, reusing ActionService. Runs as the flow (Current.executed_by), so the
# activities say "Fluxo <nome>"; a failing action is logged on the flow history
# and the next one still runs. Migrated automation rules keep their actions here
# verbatim (Flows::AutomationMigrator).
class Flows::CrmActionService < ActionService
  EXTRA_ACTIONS = %w[set_custom_attribute].freeze

  def initialize(execution, node)
    super(execution.conversation)
    @execution = execution
    @node = node
    @flow = execution.flow
  end

  def perform
    Array(@node.dig('data', 'actions')).each do |action|
      run(action['action_name'].to_s, Array(action['action_params']))
    end
  end

  private

  def allowed_actions
    AutomationRule.new.actions_attributes + EXTRA_ACTIONS
  end

  def run(name, params)
    raise ArgumentError, "unsupported action #{name}" unless allowed_actions.include?(name)

    @conversation.reload
    send(name, params)
    @execution.log!('crm_action', node: @node, action_name: name)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: @account).capture_exception
    @execution.log!('crm_action_failed', node: @node, action_name: name, error: e.message.truncate(200))
  end

  def flow_attributes
    { flow_execution_id: @execution.id, flow_node_id: @node['id'], flow_name: @flow.name }
  end

  def render(text)
    Flows::Text.render(text, @execution)
  end

  def set_custom_attribute(params) # rubocop:disable Naming/AccessorMethodName
    params.each do |param|
      record = param['target'] == 'contact' ? @conversation.contact : @conversation
      record.update!(custom_attributes: (record.custom_attributes || {}).merge(param['key'] => render(param['value'])))
    end
  end

  # Takes the block's `{ target, key }` rows, and the Automations' plain conversation keys.
  def remove_custom_attribute(params)
    params.each do |param|
      target, key = param.is_a?(Hash) ? [param['target'], param['key']] : ['conversation', param]
      record = target == 'contact' ? @conversation.contact : @conversation
      record.update!(custom_attributes: (record.custom_attributes || {}).except(key.to_s))
    end
  end

  def add_private_note(params)
    content = render(params[0])
    return if content.blank? || conversation_a_tweet?

    Messages::MessageBuilder.new(nil, @conversation, content: content, private: true, content_attributes: flow_attributes).perform
  end

  # `[text, template_params, { marketing: true }]`, as in the Automations: the template goes only when
  # WhatsApp Cloud would refuse the text (24 h window closed).
  def send_message(params)
    return if conversation_a_tweet?

    options = params[2].is_a?(Hash) ? params[2].with_indifferent_access : {}
    return if options[:marketing].to_s == 'true' && @conversation.contact.marketing_opt_out?

    message = { content: params[0], private: false, content_attributes: flow_attributes }
    message[:template_params] = params[1] if params[1].present? && @conversation.requires_whatsapp_template?
    Messages::MessageBuilder.new(nil, @conversation, message).perform
  end

  def send_attachment(blob_ids)
    return if conversation_a_tweet?

    blobs = @flow.files.blobs.where(id: blob_ids)
    return if blobs.blank?

    Messages::MessageBuilder.new(nil, @conversation, content: nil, private: false, attachments: blobs.to_a,
                                                     content_attributes: flow_attributes).perform
  end

  # Receivers of migrated rules keep getting the same event name.
  def send_webhook_event(webhook_url)
    event_name = @flow.trigger.dig('event', 'event_name').presence || 'flow'
    WebhookJob.perform_later(webhook_url[0], @conversation.webhook_data.merge(event: "automation_event.#{event_name}"),
                             secret: AutomationRules::WebhookSecret.value)
  end

  def send_email_to_team(params)
    @account.teams.where(id: params[0][:team_ids] || params[0]['team_ids']).find_each do |team|
      break unless @account.within_email_rate_limit?

      TeamNotifications::AutomationNotificationMailer.conversation_creation(@conversation, team, params[0][:message] || params[0]['message'])
                                                     &.deliver_now
      @account.increment_email_sent_count
    end
  end

  def start_flow(flow_ids)
    flow = @account.flows.live.find_by(id: Array(flow_ids).first)
    Flows::StartService.new(flow: flow, conversation: @conversation, started_by: :automation).perform if flow
  end

  def scheduled_message_attachment_blob(blob_id)
    return if blob_id.blank?

    @flow.files.blobs.find_by(id: blob_id)
  end
end
