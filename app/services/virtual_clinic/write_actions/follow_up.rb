# `criar_follow_up`: a scheduled message that holds when the patient replies
# first (`hold_on_reply`), so it only goes out to whoever stopped answering.
class VirtualClinic::WriteActions::FollowUp < VirtualClinic::WriteActions::ScheduleMessage
  def self.description
    'Propõe um follow-up: uma mensagem agendada que não sai se o paciente responder antes. ' \
      'Só é feito depois que a pessoa aprovar no cartão.'
  end

  private

  def summary_key
    'follow_up'
  end

  def hold_on_reply?
    true
  end
end
