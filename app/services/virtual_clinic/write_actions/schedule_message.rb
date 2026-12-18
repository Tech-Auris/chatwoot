# `agendar_mensagem`: a message to the patient, sent by the clinic's own
# scheduled messages at the chosen time.
class VirtualClinic::WriteActions::ScheduleMessage < VirtualClinic::WriteActions::Base
  def self.fields
    CONVERSATION.merge('texto' => { 'type' => 'string', 'description' => 'A mensagem, como o paciente vai ler.' },
                       'quando' => { 'type' => 'string', 'description' => 'Data e hora, ISO 8601 com fuso (ex.: 2026-12-20T09:00:00-03:00).' })
  end

  def self.description
    'Propõe agendar uma mensagem para o paciente de uma conversa. Só é feito depois que a pessoa aprovar no cartão.'
  end

  def problem
    super || (I18n.t('virtual_clinic.write_actions.errors.text') if params['texto'].blank?) ||
      (I18n.t('virtual_clinic.write_actions.errors.when') unless scheduled_at&.future?)
  end

  def summary
    I18n.t("virtual_clinic.write_actions.summary.#{summary_key}", when: scheduled_at&.strftime('%d/%m/%Y %H:%M'),
                                                                  text: params['texto'].to_s.truncate(200))
  end

  def allowed?(account_user)
    super && ScheduledMessagePolicy.new(context(account_user), conversation.scheduled_messages.new).create?
  end

  def execute!(user)
    scheduled = conversation.scheduled_messages.create!(account: account, inbox: conversation.inbox, author: user, status: :pending,
                                                        content: params['texto'], scheduled_at: scheduled_at, hold_on_reply: hold_on_reply?)
    Rails.configuration.dispatcher.dispatch(Events::Types::SCHEDULED_MESSAGE_CREATED, Time.zone.now, scheduled_message: scheduled)
    scheduled
  end

  private

  def summary_key
    'schedule_message'
  end

  def hold_on_reply?
    false
  end

  def scheduled_at
    Time.zone.iso8601(params['quando'].to_s)
  rescue ArgumentError
    nil
  end
end
