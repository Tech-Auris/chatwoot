# The "Fontes" footer of an answer (T11), built by the server from the MCP
# tools that were called and their date arguments, never from the model's
# text. A tool with a period (`desde`/`ate`) shows the one it used, defaults
# included (the last 7 days up to today); the others show "now".
module VirtualClinic::Sources
  DEFAULT_DAYS = 7

  module_function

  # `period_tools`: the MCP tools whose schema has `desde`.
  def build(tool_calls, period_tools:, today: Time.zone.today)
    items = tool_calls.filter_map do |call|
      name = call[:name].to_s
      next unless VirtualClinic::ToolPolicy::READ_TOOLS.include?(name)

      period_tools.include?(name) ? period(name, call[:arguments] || {}, today) : { 'tool' => name }
    end
    items.uniq
  end

  def period(name, arguments, today)
    arguments = arguments.stringify_keys
    { 'tool' => name, 'from' => date(arguments['desde']) || (today - DEFAULT_DAYS.days).iso8601,
      'to' => date(arguments['ate']) || today.iso8601 }
  end

  def date(value)
    Date.iso8601(value.to_s).iso8601
  rescue Date::Error
    nil
  end
end
