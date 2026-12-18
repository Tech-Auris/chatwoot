# An AI teammate answers a mention in a room (VirtualClinic::RoomAnswer).
class VirtualClinic::RoomAnswerJob < ApplicationJob
  queue_as :auris_agents

  def perform(answer_id, question_id)
    answer = VirtualClinicMessage.find_by(id: answer_id)
    question = VirtualClinicMessage.find_by(id: question_id)
    VirtualClinic::RoomAnswer.new(answer, question).perform if answer && question
  end
end
