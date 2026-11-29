# The Ação no CRM block's actions, reusing the Automations' ActionService. Runs
# as the flow (Current.executed_by), so the activities say "Fluxo <nome>"; a
# failing action is logged on the flow history and the next one still runs.
class Flows::CrmActionService < ActionService
  ALLOWED_ACTIONS = %w[add_label remove_label set_custom_attribute remove_custom_attribute move_to_funnel_stage move_to_pipeline_stage
                       change_priority assign_origem add_private_note trigger_conversion_event].freeze

  def initialize(execution, node)
    super(execution.conversation)
    @execution = execution
    @node = node
  end

  def perform
    Array(@node.dig('data', 'actions')).each do |action|
      run(action['action_name'].to_s, Array(action['action_params']))
    end
  end

  private

  def run(name, params)
    raise ArgumentError, "unsupported action #{name}" unless ALLOWED_ACTIONS.include?(name)

    @conversation.reload
    send(name, params)
    @execution.log!('crm_action', node: @node, action_name: name)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: @account).capture_exception
    @execution.log!('crm_action_failed', node: @node, action_name: name, error: e.message.truncate(200))
  end

  def set_custom_attribute(params) # rubocop:disable Naming/AccessorMethodName
    params.each do |param|
      value = Flows::Text.render(param['value'], @execution)
      record = param['target'] == 'contact' ? @conversation.contact : @conversation
      record.update!(custom_attributes: (record.custom_attributes || {}).merge(param['key'] => value))
    end
  end

  def remove_custom_attribute(params)
    params.each do |param|
      record = param['target'] == 'contact' ? @conversation.contact : @conversation
      record.update!(custom_attributes: (record.custom_attributes || {}).except(param['key'].to_s))
    end
  end

  def add_private_note(params)
    content = Flows::Text.render(params[0], @execution)
    return if content.blank?

    Messages::MessageBuilder.new(nil, @conversation, content: content, private: true,
                                                     content_attributes: { flow_execution_id: @execution.id }).perform
  end
end
