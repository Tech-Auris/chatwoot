# How a flow runs: once per contact (the default: it talks to each one), or once for the whole
# list (`run_mode: once`, "Uma execução só"): an integration run without contact or conversation,
# started by the schedule or "Executar agora", that loads Públicos and sends them out.
module Flows::RunMode
  ONCE_TRIGGERS = %w[scheduled manual].freeze
  # The only blocks that make sense without a conversation.
  ONCE_TYPES = %w[start settings sticky audience webhook wait end].freeze

  module_function

  def once?(trigger)
    trigger ||= {}
    ONCE_TRIGGERS.include?(trigger['type']) && trigger['run_mode'] == 'once'
  end
end
