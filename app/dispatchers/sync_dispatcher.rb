class SyncDispatcher < BaseDispatcher
  def dispatch(event_name, timestamp, data)
    event_object = Events::Base.new(event_name, timestamp, data)
    publish(event_object.method_name, event_object)
  end

  def listeners
    [
      ActionCableListener.instance,
      AgentBotListener.instance,
      # Sync (not async): we need `Current.user` to identify the IA.
      AiAssignmentListener.instance,
      # Sync: a patient's message must be claimed by a flow before its webhook reaches n8n.
      FlowClaimListener.instance
    ]
  end
end
