module AiStatusActivityMessageHandler
  extend ActiveSupport::Concern

  private

  # Emits an activity message ("X acionou a IA" / "X desligou a IA") whenever the
  # effective AI status changes. Works in both account modes:
  #   - attribute mode: triggered by `ai_enabled` column saved_change
  #   - legacy mode:    triggered by add/remove of the `agente-off` label
  def handle_ai_status_change(user_name)
    new_state = ai_status_change_new_state
    return if new_state.nil?

    content = ai_status_activity_content(new_state, user_name)
    return if content.blank?

    ::Conversations::ActivityMessageJob.perform_later(self, activity_message_params(content))
  end

  def ai_status_change_new_state
    if account.ai_status_uses_attribute?
      return nil unless saved_change_to_attribute?(:ai_enabled)

      ai_enabled
    else
      detect_ai_state_from_label_change
    end
  end

  def detect_ai_state_from_label_change
    return nil unless saved_change_to_label_list?

    previous_labels, current_labels = previous_changes[:label_list]
    return nil unless previous_labels.is_a?(Array) && current_labels.is_a?(Array)

    had_off = previous_labels.include?('agente-off')
    has_off = current_labels.include?('agente-off')
    return nil if had_off == has_off

    !has_off
  end

  def ai_status_activity_content(new_state, user_name)
    # The automatic turn-off runs while ingesting the patient's message in a
    # background job, where the default locale is English, so it uses the account's.
    if !new_state && Current.ai_off_reason
      return I18n.t("conversations.activity.ai_auto_off.#{Current.ai_off_reason}", user_name: user_name, locale: account.locale)
    end

    key = new_state ? 'enabled' : 'disabled'
    actor_name = user_name.presence || automation_actor_name
    return I18n.t("conversations.activity.ai_status.#{key}_system") if actor_name.blank?

    I18n.t("conversations.activity.ai_status.#{key}", user_name: actor_name)
  end

  # Automation rules run without a current user. The status change activity
  # already names them through `automation.system_name`, so the AI status
  # message keeps the same wording instead of dropping the actor.
  def automation_actor_name
    case Current.executed_by
    when AutomationRule then I18n.t('automation.system_name')
    when Flow then I18n.t('flows.system_name', name: Current.executed_by.name)
    end
  end
end
