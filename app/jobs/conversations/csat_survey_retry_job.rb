# Second pass of the CSAT survey for a conversation whose survey rules blocked it at resolution
# time (see CsatSurveyListener). Queued on `default` rather than `low` so it runs on any worker
# setup that only consumes the higher-priority queues.
class Conversations::CsatSurveyRetryJob < ApplicationJob
  queue_as :default

  def perform(conversation)
    CsatSurveyService.new(conversation: conversation).perform
  end
end
