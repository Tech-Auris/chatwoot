# Turns a chart of an answer into a pin (T14): the chart's look (type, title,
# series names) and the MCP queries of that answer, with `desde`/`ate` kept
# as days from the answer's day, so the card shows the same window, moved to
# today. No number of the chart is kept.
class VirtualClinic::PinBuilder
  DATES = %w[desde ate].freeze

  def initialize(message, chart_index)
    @message = message
    @chart = @message.attachments.select { |item| VirtualClinic::RenderChartTool::TYPES.include?(item['type']) }[chart_index.to_i]
  end

  def attributes
    return if @chart.nil?

    { agent_key: @message.thread.agent_key, title: @chart['title'], chart_type: @chart['type'],
      series_names: Array(@chart['series']).pluck('name'), queries: queries }
  end

  private

  def queries
    calls = @message.tool_calls.select { |call| VirtualClinic::ToolPolicy::READ_TOOLS.include?(call['name']) }
    calls.uniq.map do |call|
      arguments = call['arguments'].to_h.except('account_id')
      { 'tool' => call['name'], 'arguments' => arguments.except(*DATES), 'offsets' => offsets(arguments) }
    end
  end

  def offsets(arguments)
    DATES.filter_map do |key|
      date = Date.iso8601(arguments[key].to_s)
      [key, (date - day).to_i]
    rescue Date::Error
      nil
    end.to_h
  end

  def day
    @day ||= @message.created_at.in_time_zone(@message.thread.account.local_time_zone).to_date
  end
end
