# Runs one question to the flow editor's AI assistant (it can take longer than a request may) and
# pushes the answer to the user who asked, matched by `request_id`.
class Flows::AssistantJob < ApplicationJob
  queue_as :high

  # `input`: { 'messages' => [{ 'role', 'content' }], 'draft_graph' => {...}, 'trigger' => {...} }
  def perform(flow, user, request_id, input)
    result = Flows::AssistantService.new(flow, messages: input['messages'], graph: input['draft_graph'], trigger: input['trigger']).perform
    ActionCable.server.broadcast(user.pubsub_token, { event: 'flow_assistant.reply',
                                                      data: { account_id: flow.account_id, flow_id: flow.id, request_id: request_id,
                                                              **result.to_h } })
  end
end
