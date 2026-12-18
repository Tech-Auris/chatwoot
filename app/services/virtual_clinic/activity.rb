# "What the agents are doing" (T01c): the steps of one answer, live, for the
# person who asked. One run per question (`run_id` = the id of the answer the
# person is waiting for); a teammate asked along the way (T15) adds its steps
# to the same run. Each step goes out as `auris_agents.activity` and the run is
# kept in Redis for TTL, so whoever reloads the page mid-work sees it again.
#
# Steps carry only a label key (VirtualClinic::ActivityLabels) and, for a
# hand-off, the teammate's name: never tool arguments or the request.
class VirtualClinic::Activity
  EVENT = 'auris_agents.activity'.freeze
  TTL = 10.minutes
  FINAL_STATES = %w[done stopped failed].freeze

  # The runs going on in a conversation of the user (at most one per question).
  def self.running(user:, thread:)
    data = Redis::Alfred.get(key(thread.id))
    run = data && JSON.parse(data)
    run && run['user_id'] == user.id ? [run.except('user_id')] : []
  end

  def self.key(thread_id)
    "auris_agents:activity:ai_thread:#{thread_id}"
  end

  # `root`: the answer the person is waiting for (the top of a hand-off chain).
  def initialize(root)
    @root = root
    @thread = root.thread
  end

  def run_id
    @root.id
  end

  # A new step: the one before it ends now.
  def step!(state, label_key, agent_key:, label_args: {})
    run = load_run
    close_last(run)
    step = { 'step_id' => SecureRandom.hex(4), 'agent_key' => agent_key, 'state' => state.to_s, 'label_key' => label_key,
             'label_args' => label_args.slice(:name).stringify_keys, 'started_at' => now, 'finished_at' => nil }
    run['steps'] << step
    store(run)
    publish(step)
  end

  # The run ended (`done`, `stopped` or `failed`): the last step closes and the
  # bar fades out. Returns the steps, kept on the final message.
  def finish!(state, agent_key:)
    run = load_run
    close_last(run)
    Redis::Alfred.delete(self.class.key(@thread.id))
    publish('step_id' => SecureRandom.hex(4), 'agent_key' => agent_key, 'state' => state.to_s, 'label_key' => nil,
            'label_args' => {}, 'started_at' => now, 'finished_at' => now)
    run['steps']
  end

  private

  def load_run
    data = Redis::Alfred.get(self.class.key(@thread.id))
    run = data && JSON.parse(data)
    return run if run && run['run_id'] == run_id

    { 'run_id' => run_id, 'user_id' => @thread.user_id, 'account_id' => @thread.account_id,
      'conversation' => conversation, 'steps' => [] }
  end

  def close_last(run)
    last = run['steps'].last
    last['finished_at'] ||= now if last
  end

  def store(run)
    Redis::Alfred.setex(self.class.key(@thread.id), run.to_json, TTL)
  end

  def conversation
    { 'type' => 'ai_thread', 'id' => @thread.id }
  end

  def publish(step)
    Rails.logger.info("[AurisAgents] activity run=#{run_id} agent=#{step['agent_key']} state=#{step['state']} label=#{step['label_key']}")
    ActionCable.server.broadcast(@thread.user.pubsub_token, { event: EVENT, data: step.merge(
      'account_id' => @thread.account_id, 'run_id' => run_id, 'conversation' => conversation
    ) })
  end

  def now
    Time.current.to_f.round(3)
  end
end
