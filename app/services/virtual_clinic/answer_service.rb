# Answers one question to an AI teammate: runs the persona's model with its
# MCP tools on the clinic's own OpenAI key, stores the answer (text, tools
# used, charts) and what it spent on the pending assistant message, and
# pushes it to the user. While it runs, the user sees the text as it is
# written (deltas every 150 ms) and which tool is being used.
#
# What it spent covers every OpenAI call of the answer: each round of tools
# (RubyLLM only hands back the last one), the retry of an empty answer and
# the calls of an answer that failed.
class VirtualClinic::AnswerService
  include VirtualClinic::AnswerActivity

  HISTORY_SIZE = 20
  MAX_TOOL_CALLS = 8
  EMPTY_ANSWER = 'Não consegui montar uma resposta agora. Tente perguntar de outro jeito.'.freeze
  KEY_REFUSED = 'A chave da OpenAI da clínica foi recusada. Confira em Configurações → Integrações → OpenAI.'.freeze
  DATA_UNAVAILABLE = 'Não consegui consultar os dados agora. Tente de novo em instantes.'.freeze
  STOPPED = 'Resposta interrompida.'.freeze
  DELTA_INTERVAL = 0.15

  # `delegated`: asked by another AI teammate (AskTeammateTool), so it can't
  # ask anyone itself and nothing is pushed to the user's chat. `run`: the
  # teammate works on its own (a routine or a background task, see
  # VirtualClinic::RunExecutor) with `budget` tool calls; `silent` lets it say
  # there is nothing new.
  def initialize(answer, delegated: false, run: nil, silent: false, budget: MAX_TOOL_CALLS)
    @answer = answer
    @delegated = delegated
    @run = run
    @silent = silent
    @budget = budget
    @thread = answer.thread
    @persona = VirtualClinic::Persona.find!(@thread.agent_key, account: @thread.account)
    @calls = []
  end

  def perform
    check_stop!
    activity.step!(:thinking, VirtualClinic::ActivityLabels::UNDERSTANDING, agent_key: @persona.key) unless @delegated
    response = ask
    response ||= ask
    return finish(status: :failed, content: EMPTY_ANSWER) if response.nil?

    finish(status: stopped? ? :cancelled : :done, content: response.content)
  rescue VirtualClinic::Stop::Stopped
    finish(status: :cancelled, content: @streamed.presence || STOPPED)
  rescue RubyLLM::UnauthorizedError, RubyLLM::PaymentRequiredError, RubyLLM::ForbiddenError
    finish(status: :failed, content: KEY_REFUSED)
  rescue VirtualClinic::McpClient::Error, RubyLLM::Error => e
    Rails.logger.warn("[VirtualClinic] answer #{@answer.id} failed: #{e.class} #{e.message}")
    finish(status: :failed, content: DATA_UNAVAILABLE)
  end

  private

  # The person pressed Stop on this answer, or on the one that asked this teammate.
  def stopped?
    VirtualClinic::Stop.requested?(@answer.id, *chain.map(&:id))
  end

  # The answers that handed the question down to this one (T15).
  def chain
    @chain ||= @answer.handoff_chain
  end

  def check_stop!
    raise VirtualClinic::Stop::Stopped if stopped?
  end

  # The model's reply, or nil when it came back empty (gpt-5.1 does that).
  def ask
    @tool_calls = []
    @charts = []
    @streamed = +''
    Llm::Config.with_api_key(VirtualClinicPolicy.openai_api_key(@thread.account)) do |context|
      response = build_chat(context).ask(question.content) { |chunk| stream(chunk) }
      response.content.presence && response
    end
  end

  # Sends the text written so far, at most every DELTA_INTERVAL.
  def stream(chunk)
    return if chunk.content.blank?

    @streamed << chunk.content
    now = monotonic_now
    return if @last_delta && now - @last_delta < DELTA_INTERVAL

    @last_delta = now
    push('virtual_clinic.message.delta', content: @streamed.dup)
  end

  def monotonic_now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # Straight to the user's socket: deltas must arrive in order and fast.
  def push(event, **data)
    return if @delegated

    ActionCable.server.broadcast(@thread.user.pubsub_token,
                                 { event: event, data: { id: @answer.id, persona: @thread.agent_key, account_id: @thread.account_id, **data } })
  end

  def build_chat(context)
    chat = context.chat(model: @persona.model).with_instructions(instructions).with_tools(*tools)
    chat.on_tool_call do |call|
      check_stop!
      track_tool_call(call)
      # What came before a tool call is the model thinking aloud: start over.
      @streamed = +''
    end
    track_usage(chat)
    history.each { |message| chat.add_message(role: message.role.to_sym, content: message.content) }
    chat
  end

  # The persona's own instructions, then what it remembers (as data).
  def instructions
    memory = VirtualClinic::MemoryPrompt.for(account: @thread.account, user: @thread.user, agent_key: @persona.key)
    "#{@persona.instructions(account: @thread.account, user: @thread.user)}\n\n#{memory}"
  end

  # The persona's skill tools this person may use (VirtualClinic::ToolPolicy).
  def tools
    client = VirtualClinic::McpClient.new(@thread.user.access_token.token)
    budget = VirtualClinic::ToolBudget.new(@budget)
    policy = VirtualClinic::ToolPolicy.new(account: @thread.account, user: @thread.user, agent_key: @persona.key)
    data_tools = allowed_definitions(client, policy).map do |definition|
      VirtualClinic::McpTool.new(client: client, account_id: @thread.account_id, definition: definition, budget: budget, policy: policy)
    end
    data_tools + action_tools(policy) + teammate_tools + chart_tools + memory_tools + routine_tools + silent_tools
  end

  # MCP tools are read-only here: a write is never run straight from the MCP.
  def allowed_definitions(client, policy)
    allowed = policy.permit(@persona.tools) - VirtualClinic::ToolPolicy.write_tools
    definitions = client.tools.select { |tool| allowed.include?(tool['name']) }
    @period_tools = definitions.select { |tool| tool.dig('inputSchema', 'properties', 'desde') }.pluck('name')
    definitions
  end

  # The footer "Fontes" (T11): from the tools called, not from the text.
  def sources
    today = Time.current.in_time_zone(@thread.account.local_time_zone).to_date
    items = VirtualClinic::Sources.build(@tool_calls || [], period_tools: @period_tools || [], today: today)
    items.any? ? [{ 'type' => 'sources', 'items' => items }] : []
  end

  # The persona's write actions (Padrão): each one only proposes (T10).
  def action_tools(policy)
    return [] if @delegated || !plan?('write_actions')

    (policy.permit(@persona.tools) & VirtualClinic::ToolPolicy.write_tools).map do |key|
      VirtualClinic::ProposeActionTool.new(action_key: key, answer: @answer, agent_key: @persona.key, attachments: @charts, run: @run)
    end
  end

  # A silent routine may end with nothing new to say (T07).
  def silent_tools
    @run && @silent ? [VirtualClinic::NoUpdateTool.new(@run)] : []
  end

  # Proposing a routine and starting a background task (Padrão), only in a
  # conversation: a run does not start other runs.
  def routine_tools
    return [] if @delegated || @run

    tools = []
    tools << VirtualClinic::ProposeRoutineTool.new(thread: @thread, persona: @persona, attachments: @charts) if plan?('routines')
    tools << VirtualClinic::StartTaskTool.new(thread: @thread, persona: @persona) if plan?('tasks')
    tools
  end

  def plan?(feature)
    VirtualClinic::Plan.allows?(@thread.account, feature)
  end

  # Remembering works on both plans; forgetting is a Padrão feature.
  def memory_tools
    tools = [VirtualClinic::RememberTool.new(thread: @thread, agent_key: @persona.key)]
    tools << VirtualClinic::SearchHistoryTool.new(thread: @thread) if !@delegated && plan?('history_search')
    tools << VirtualClinic::ForgetTool.new(thread: @thread, agent_key: @persona.key) if VirtualClinic::Plan.allows?(@thread.account, 'memory_edit')
    tools
  end

  def chart_tools
    @delegated ? [] : [VirtualClinic::RenderChartTool.new(@charts)]
  end

  # At most HANDOFF_DEPTH hops, and never back to someone up the chain.
  def teammate_tools
    return [] if chain.size >= VirtualClinic::Limits::HANDOFF_DEPTH

    up_the_chain = chain.map { |message| message.thread.agent_key }
    @persona.teammates.reject { |teammate| up_the_chain.include?(teammate.key) }
            .select { |teammate| VirtualClinic::AskTeammateTool.allowed?(@thread, teammate) }
            .map { |teammate| VirtualClinic::AskTeammateTool.new(answer: @answer, asker: @persona, teammate: teammate, attachments: @charts) }
  end

  def question
    @question ||= @thread.messages.user.where(id: ...@answer.id).last
  end

  def history
    @thread.messages.done.where(id: ...question.id).last(HISTORY_SIZE)
  end

  # Each OpenAI call ends in an assistant message with its tokens; tool
  # results end with none.
  def track_usage(chat)
    chat.on_end_message { |message| @calls << message if message.role == :assistant && message.tokens }
  end

  # Priced at the persona's model: OpenAI answers with a dated model name that
  # RubyLLM's price list doesn't know. Nil when the model has no price there.
  def usage
    { model: @persona.model, llm_calls: @calls.size,
      input_tokens: @calls.sum { |call| call.input_tokens.to_i },
      cached_tokens: @calls.sum { |call| call.cached_tokens.to_i },
      output_tokens: @calls.sum { |call| call.output_tokens.to_i },
      cost_usd: @calls.empty? ? 0 : RubyLLM::Cost.aggregate(@calls.map { |call| call.cost(model: @persona.model) }).total }
  end

  # A question that looks like a correction is checked after the answer (T13).
  def learn_from_correction
    return if @delegated || @run || !VirtualClinic::CorrectionDetector.candidate?(question&.content)

    VirtualClinic::CorrectionJob.perform_later(@answer.id)
  end

  def finish(**attributes)
    VirtualClinicPendingAction.discard_for(message_id: @answer.id, run_id: @run&.id) if attributes[:status] == :cancelled
    learn_from_correction if attributes[:status] == :done
    finish_activity(attributes[:status])
    @answer.update!(tool_calls: @tool_calls || [], attachments: (@charts || []) + sources, **usage, **attributes)
    return if @delegated

    ActionCableBroadcastJob.perform_later([@thread.user.pubsub_token], 'virtual_clinic.message.updated', @answer.push_event_data)
  end
end
