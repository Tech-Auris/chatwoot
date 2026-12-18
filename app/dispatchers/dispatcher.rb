class Dispatcher
  include Singleton

  attr_reader :async_dispatcher, :sync_dispatcher

  def self.dispatch(event_name, timestamp, data, async = false)
    Rails.configuration.dispatcher.dispatch(event_name, timestamp, data, async)
  end

  def initialize
    @sync_dispatcher = SyncDispatcher.new
    @async_dispatcher = AsyncDispatcher.new
  end

  def dispatch(event_name, timestamp, data, _async = false)
    return if held_account?(data)

    data = data.merge(flow_chain_depth: Current.flow_chain_depth) if Current.flow_chain_depth
    @sync_dispatcher.dispatch(event_name, timestamp, data)
    @async_dispatcher.dispatch(event_name, timestamp, data)
  end

  def load_listeners
    @sync_dispatcher.load_listeners
    @async_dispatcher.load_listeners
  end

  private

  # The patients' messages a suspended account keeps for the delinquency
  # ladder (Account#holding_messages?) go into the conversations, but nothing
  # reacts to them: no AI, n8n or account webhook, automation, flow or
  # notification. Every one of those listens here.
  def held_account?(data)
    record = data.values_at(:message, :conversation, :contact, :inbox).compact.first
    record.present? && record.account.holding_messages?
  end
end
