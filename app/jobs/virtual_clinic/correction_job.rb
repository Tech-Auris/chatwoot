# After an answer whose question looks like a correction (T13).
class VirtualClinic::CorrectionJob < ApplicationJob
  queue_as :auris_agents

  def perform(answer_id)
    answer = VirtualClinicMessage.find_by(id: answer_id)
    VirtualClinic::CorrectionLearner.new(answer).perform if answer
  end
end
