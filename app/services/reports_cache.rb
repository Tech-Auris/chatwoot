# Keeps the result of a report screen for a few minutes in the Chatwoot Redis,
# so everyone opening the same screen with the same filters (and seeing the
# same caixas) reuses one computation instead of hitting the database again.
#
# The key is built from the account, the endpoint, a visibility scope (for the
# Início, the caixas the numbers were computed from, never the user) and the
# normalized params, so two users who see different caixas never share a key.
#
# Only one request computes a cold key: it takes a short lock and the others
# wait for its result (up to WAIT_TIMEOUT, then they compute on their own).
# An expiring key is served stale for RACE_CONDITION_TTL while one request
# recomputes it.
#
# TTLs come from env vars, read on each call (changing them needs a container
# restart, no new image): REPORTS_CACHE_TTL_SECONDS=0 turns the cache off (any
# other value keeps it on) and REPORTS_CACHE_TTL_SECONDS_<KIND> sets the TTL of
# one kind. Tests run with it off unless REPORTS_CACHE_TTL_SECONDS is set.
class ReportsCache
  NAMESPACE = 'reports_cache'.freeze
  DEFAULT_TTLS = {
    home: 300,
    live: 45,
    open_period: 180,
    closed_period: 3600,
    template_analytics: 600
  }.freeze
  RACE_CONDITION_TTL = 10.seconds
  LOCK_TTL = 30.seconds
  WAIT_TIMEOUT = 10.seconds
  WAIT_STEP = 0.2
  STATS_TTL = 8.days

  class << self
    # Returns the cached value for the key, computing it with the block on a
    # miss. The block result must be JSON-like (it is stored as `as_json`).
    def fetch(kind:, endpoint:, account_id:, scope:, params:, &)
      ttl = ttl_for(kind)
      return yield if ttl.zero?

      new(ttl: ttl, endpoint: endpoint, account_id: account_id, key: key_for(account_id, endpoint, scope, params)).fetch(&)
    end

    def ttl_for(kind)
      return 0 if ENV.fetch('REPORTS_CACHE_TTL_SECONDS', Rails.env.test? ? '0' : nil) == '0'

      ENV.fetch("REPORTS_CACHE_TTL_SECONDS_#{kind.to_s.upcase}", DEFAULT_TTLS.fetch(kind)).to_i
    end

    # Floors a unix timestamp to the TTL of the kind, so requests a few
    # seconds apart (e.g. "until now") land on the same key and compute the
    # same window. Not rounded when the cache is off.
    def round_time(value, kind)
      return if value.blank?

      ttl = ttl_for(kind)
      ttl.zero? ? value.to_i : (value.to_i / ttl) * ttl
    end

    # Reports of a period that already ended never change, so they keep
    # longer; one that includes now keeps a few minutes.
    def period_kind(until_time)
      until_time.present? && until_time.to_i <= Time.current.to_i ? :closed_period : :open_period
    end

    # Reports and live reports compute the whole account, and ReportPolicy
    # lets administrators and managers open them: they share one scope. Anyone
    # else let in (e.g. a custom role) gets a scope of their own, so a future
    # narrower rule can never leak a cached result.
    def report_scope(account_user)
      account_user.administrator? || account_user.manager? ? 'account' : "account_user:#{account_user.id}"
    end

    # The Chatwoot Redis pool Rack::Attack already caches in; not Rails.cache,
    # which is a per-container file store in production.
    def store
      @store ||= ActiveSupport::Cache::RedisCacheStore.new(redis: $velma, pool: false, namespace: NAMESPACE) # rubocop:disable Style/GlobalVars
    end

    def redis(&)
      $velma.with(&) # rubocop:disable Style/GlobalVars
    end

    def stats(date = Time.zone.today)
      redis { |conn| conn.hgetall(stats_key(date)) }
    end

    def stats_key(date)
      "#{NAMESPACE}:stats:#{date.iso8601}"
    end

    private

    def key_for(account_id, endpoint, scope, params)
      digest = Digest::SHA256.hexdigest([scope, params].to_json)
      "#{account_id}:#{endpoint}:#{digest}"
    end
  end

  def initialize(ttl:, endpoint:, account_id:, key:)
    @ttl = ttl
    @endpoint = endpoint
    @account_id = account_id
    @key = key
  end

  def fetch(&)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    @outcome = :hit
    value = read_or_compute(&)
    track(started)
    value
  end

  private

  def store
    self.class.store
  end

  # On a miss the block returns straight from here: the value is written by
  # `compute` (or by the request we waited for), not by `store.fetch`.
  def read_or_compute(&)
    store.fetch(@key, expires_in: @ttl.seconds, race_condition_ttl: RACE_CONDITION_TTL) do
      return cold_fetch(&)
    end
  end

  def cold_fetch(&)
    return wait_for_other || compute(&) unless acquire_lock

    begin
      compute(&)
    ensure
      release_lock
    end
  end

  def compute
    @outcome = :miss
    value = yield.as_json
    store.write(@key, value, expires_in: @ttl.seconds, race_condition_ttl: RACE_CONDITION_TTL)
    value
  end

  def wait_for_other
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + WAIT_TIMEOUT
    while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
      sleep WAIT_STEP
      value = store.read(@key)
      next if value.nil?

      @outcome = :wait
      return value
    end
    nil
  end

  def acquire_lock
    self.class.redis { |conn| conn.set(lock_key, '1', nx: true, ex: LOCK_TTL.to_i) }
  end

  def release_lock
    self.class.redis { |conn| conn.del(lock_key) }
  end

  def lock_key
    "#{NAMESPACE}:lock:#{@key}"
  end

  def track(started)
    ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    Rails.logger.info("[reports_cache] #{@outcome} endpoint=#{@endpoint} account=#{@account_id} ms=#{ms}")
    stats_key = self.class.stats_key(Time.zone.today)
    self.class.redis do |conn|
      conn.hincrby(stats_key, "#{@endpoint}:#{@outcome}", 1)
      conn.expire(stats_key, STATS_TTL.to_i)
    end
  end
end
