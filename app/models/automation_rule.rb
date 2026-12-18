# == Schema Information
#
# Table name: automation_rules
#
#  id                      :bigint           not null, primary key
#  actions                 :jsonb            not null
#  active                  :boolean          default(TRUE), not null
#  conditions              :jsonb            not null
#  description             :text
#  event_name              :string           not null
#  execution_delay         :integer
#  execution_delay_trigger :string
#  flow_backup             :jsonb
#  name                    :string           not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  account_id              :bigint           not null
#  flow_id                 :bigint
#
# Indexes
#
#  index_automation_rules_on_account_id  (account_id)
#  index_automation_rules_on_flow_id     (flow_id)
#
class AutomationRule < ApplicationRecord
  include Auditable
  auditable

  include Rails.application.routes.url_helpers
  include Reauthorizable

  MAX_SCHEDULED_MESSAGE_DELAY_MINUTES = 999 * 24 * 60 # 999 days
  EXECUTION_DELAY_RANGE = (10..43_200) # minutes: 10 min to 30 days
  # Conversation-level delayed rules key their episode on status; only status and attributes
  # that never change after the delay (inbox) are safe to also filter on.
  DELAYED_CONVERSATION_ATTRIBUTES = %w[status inbox_id].freeze
  # A conversation-level wait that is not about a status. `inactivity` measures the time since
  # anything at all happened on the conversation, so its episode is anchored on activity rather
  # than on status_changed_at. Nil keeps the status episode, which is what every older rule means.
  EXECUTION_DELAY_TRIGGERS = %w[inactivity].freeze
  APPOINTMENT_UPCOMING_EVENT = 'appointment_upcoming'.freeze

  belongs_to :account
  # Set on the hidden rule that is a flow's "Evento" trigger (Flows::TriggerRuleSync); such a rule is not
  # listed in the Automations and its only action starts the flow.
  belongs_to :flow, optional: true
  has_many :scheduled_messages, as: :author, dependent: :nullify
  has_many :pending_executions, class_name: 'AutomationRulePendingExecution', dependent: :delete_all
  has_many_attached :files

  validate :json_conditions_format
  validate :json_actions_format
  validate :query_operator_presence
  validate :query_operator_value
  validate :scheduled_message_params
  validate :funnel_move_loss_reason
  validates :account_id, presence: true
  validates :execution_delay, numericality: { only_integer: true, in: EXECUTION_DELAY_RANGE }, allow_nil: true
  validates :execution_delay_trigger, inclusion: { in: EXECUTION_DELAY_TRIGGERS }, allow_nil: true
  validate :execution_delay_supported_conditions
  validate :execution_delay_supported_event
  validate :execution_delay_trigger_supported_event

  after_update_commit :reauthorized!, if: -> { saved_change_to_conditions? }
  after_create_commit -> { Flows::MigrateAutomationsJob.perform_later(account) }, if: -> { flow_id.nil? && account.feature_flow_builder? }
  # Discard rows armed under the old definition; they re-arm on the next matching event.
  after_update :discard_stale_pending_executions, if: :execution_config_changed?

  scope :active, -> { where(active: true) }
  scope :standalone, -> { where(flow_id: nil) }

  def conditions_attributes
    %w[content email country_code status message_type browser_language assignee_id team_id referer city company company_name inbox_id
       mail_subject phone_number priority conversation_language labels private_note ai_enabled funnel_stage_id loss_reason_id origem
       pipeline_stage_id sender_id sender_type flow_active]
  end

  def actions_attributes
    %w[send_message add_label remove_label send_email_to_team assign_team assign_agent remove_assigned_agent
       remove_assigned_team send_webhook_event mute_conversation send_attachment change_status resolve_conversation
       open_conversation pending_conversation snooze_conversation change_priority send_email_transcript
       add_private_note create_scheduled_message enable_ai disable_ai assign_origem trigger_conversion_event
       move_to_funnel_stage move_to_pipeline_stage remove_custom_attribute start_flow].freeze
  end

  # "Consulta em N horas": `execution_delay` is how many minutes before the appointment the rule runs
  # (AutomationRules::AppointmentUpcomingJob). It is not a delayed rule.
  def appointment_upcoming?
    event_name == APPOINTMENT_UPCOMING_EVENT
  end

  # The wait is measured from the conversation's last activity instead of from a status change.
  def inactivity_trigger?
    execution_delay_trigger == 'inactivity'
  end

  def file_base_data
    files.map do |file|
      {
        id: file.id,
        automation_rule_id: id,
        file_type: file.content_type,
        account_id: account_id,
        file_url: url_for(file),
        blob_id: file.blob_id,
        filename: file.filename.to_s
      }
    end
  end

  # The stage ids of the "Etapa do funil" conditions: `funnel_stage_id` for the
  # Agendamento, `pipeline_stage_id` for a clinic pipeline.
  def condition_stage_ids(attribute_key)
    Array(conditions).select { |condition| condition['attribute_key'] == attribute_key }
                     .flat_map { |condition| Array(condition['values']) }
                     .map { |value| (value.is_a?(Hash) ? value['id'] : value).to_i }
  end

  private

  def json_conditions_format
    return if conditions.blank?

    attributes = conditions.map { |obj, _| obj['attribute_key'] }
    conditions = attributes - conditions_attributes
    conditions -= account.custom_attribute_definitions.pluck(:attribute_key)
    errors.add(:conditions, "Automation conditions #{conditions.join(',')} not supported.") if conditions.any?
  end

  def json_actions_format
    return if actions.blank?

    attributes = actions.map { |obj, _| obj['action_name'] }
    actions = attributes - actions_attributes

    errors.add(:actions, "Automation actions #{actions.join(',')} not supported.") if actions.any?
  end

  def query_operator_presence
    return if conditions.blank?

    operators = conditions.select { |obj, _| obj['query_operator'].nil? }
    errors.add(:conditions, 'Automation conditions should have query operator.') if operators.length > 1
  end

  # This validation ensures logical operators are being used correctly in automation conditions.
  # And we don't push any unsanitized query operators to the database.
  def query_operator_value
    conditions.each do |obj|
      validate_single_condition(obj)
    end
  end

  # The fire-time re-check cannot reconstruct changed_attributes, so delayed rules
  # cannot use attribute_changed conditions.
  def execution_delay_supported_conditions
    return if execution_delay.blank? || conditions.blank?
    return if conditions.none? { |obj| obj['filter_operator'] == 'attribute_changed' }

    errors.add(:execution_delay, 'cannot be used with attribute_changed conditions.')
  end

  # Conversation-level episodes key on status_changed_at alone. Mutable attributes would collapse
  # distinct periods into one episode, so only status and immutable filters (inbox) are allowed. An
  # inactivity episode is anchored on activity and its conditions are re-checked at fire time, so
  # there the whole set is safe.
  def execution_delay_supported_event # rubocop:disable Metrics/CyclomaticComplexity
    return if execution_delay.blank? || conditions.blank? || event_name == 'message_created' || inactivity_trigger? || appointment_upcoming?
    return if conditions.all? { |obj| DELAYED_CONVERSATION_ATTRIBUTES.include?(obj['attribute_key']) }

    errors.add(:execution_delay, 'only supports status and inbox conditions for conversation-level events.')
  end # rubocop:enable Metrics/CyclomaticComplexity

  # The trigger describes how a wait is anchored, so it means nothing without a wait, and inactivity
  # is about the conversation rather than about a message.
  def execution_delay_trigger_supported_event
    return if execution_delay_trigger.blank?

    errors.add(:execution_delay_trigger, 'requires an execution delay.') if execution_delay.blank?
    errors.add(:execution_delay_trigger, 'is only supported for conversation_updated rules.') if event_name != 'conversation_updated'
  end

  # Deactivating counts: without it a rule turned off and back on before its due time would still
  # run the actions the admin turned it off to stop.
  def execution_config_changed?
    return false if flow_wait_time_only_changed?

    saved_change_to_active? || saved_change_to_execution_delay? || saved_change_to_event_name? ||
      saved_change_to_conditions? || saved_change_to_actions? || saved_change_to_execution_delay_trigger?
  end

  # A flow's wait ("Cliente não respondeu") published with a new time: the conversations already
  # waiting keep the deadline they were armed with and only new waits take the new time, so nobody
  # loses the follow-up nor gets it twice. An inactivity wait reads its anchor back from the current
  # delay (AutomationRulePendingExecution#armed_anchor), so it still starts over.
  def flow_wait_time_only_changed?
    return false if flow_id.nil? || inactivity_trigger?

    delay_before, delay_after = saved_change_to_execution_delay
    delay_before.present? && delay_after.present? &&
      !saved_changes.keys.intersect?(%w[active event_name conditions actions execution_delay_trigger])
  end

  def discard_stale_pending_executions
    # armed = pending + processing, the rows the sweep would otherwise still run. Rows already
    # executing are left alone: their actions are in flight and cannot be called back.
    pending_executions.armed.delete_all
  end

  def validate_single_condition(condition)
    query_operator = condition['query_operator']

    return if query_operator.nil?
    return if query_operator.empty?

    operator = query_operator.upcase
    errors.add(:conditions, 'Query operator must be either "AND" or "OR"') unless %w[AND OR].include?(operator)
  end

  def scheduled_message_params
    return if actions.blank?

    actions.each do |action|
      next unless action['action_name'] == 'create_scheduled_message'

      validate_scheduled_message_action(action)
    end
  end

  # Moving to a stage that asks for a loss reason (Perdido, on the
  # Agendamento or on a clinic pipeline) needs one: the rule gives it as the
  # second param, `[stage_id, loss_reason_id]`.
  def funnel_move_loss_reason
    Array(actions).each do |action|
      stage_id, loss_reason_id = Array(action['action_params'])
      next if loss_reason_id.present? || !move_to_lost_stage?(action['action_name'], stage_id)

      errors.add(:actions, I18n.t('errors.automation.funnel_move.loss_reason_required'))
    end
  end

  def move_to_lost_stage?(action_name, stage_id)
    case action_name
    when 'move_to_funnel_stage' then FunnelStage.exists?(id: stage_id, requires_loss_reason: true)
    when 'move_to_pipeline_stage' then PipelineStage.lost.exists?(id: stage_id)
    else false
    end
  end

  def validate_scheduled_message_action(action)
    params = action['action_params']&.first || {}
    delay_minutes = params['delay_minutes'].to_i

    unless delay_minutes.between?(1, MAX_SCHEDULED_MESSAGE_DELAY_MINUTES)
      errors.add(:actions, I18n.t('errors.automation.scheduled_message.delay_out_of_range'))
    end

    return if params['content'].present? || params['blob_id'].present?

    errors.add(:actions, I18n.t('errors.automation.scheduled_message.content_or_attachment_required'))
  end
end

AutomationRule.include_mod_with('Audit::AutomationRule')
AutomationRule.prepend_mod_with('AutomationRule')
