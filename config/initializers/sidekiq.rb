require Rails.root.join('lib/redis/config')

schedule_file = 'config/schedule.yml'

# Customise the Sidekiq Web UI mounted at `/monitoring/sidekiq` (see
# `config/routes.rb`).
#
# - `PriorityColumnInjector`: injects a `<script>` tag that adds a
#   "Prioridade" column to the /queues page, served from
#   `public/sidekiq-priority-column.js`. Wired at the Rack layer because
#   Sidekiq 7.3 removed `Sidekiq::Web.custom_javascript=`.
# - `AurisKpisInjector`: injects an extra summary row on the dashboard
#   with daily and last-hour Processed / Failed / Success-rate KPIs,
#   sourced from counters maintained by `AurisMetricsRecorder` (server
#   middleware below).
require 'sidekiq/web'
require Rails.root.join('lib/sidekiq/priority_column_injector')
require Rails.root.join('lib/sidekiq/auris_kpis_injector')
Sidekiq::Web.use Sidekiq::PriorityColumnInjector
Sidekiq::Web.use Sidekiq::AurisKpisInjector

require Rails.root.join('lib/sidekiq/auris_metrics_recorder')
require Rails.root.join('lib/sidekiq_death_handler')

Sidekiq.configure_client do |config|
  config.redis = Redis::Config.app
end

# Logs whenever a job is pulled off Redis for execution.
class ChatwootDequeuedLogger
  def call(_worker, job, queue)
    payload = job['args'].first
    Sidekiq.logger.info("Dequeued #{job['wrapped']} #{payload['job_id']} from #{queue}")
    yield
  end
end

Sidekiq.configure_server do |config|
  config.redis = Redis::Config.app

  # A job that exhausts its retries is otherwise silent: it lands in the dead set and nobody
  # is told. For a reply that means the agent keeps seeing "sent" on a message that never went out.
  config.death_handlers << SidekiqDeathHandler.method(:call)

  config.server_middleware do |chain|
    chain.add Sidekiq::AurisMetricsRecorder
  end

  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('ENABLE_SIDEKIQ_DEQUEUE_LOGGER', false))
    config.server_middleware do |chain|
      chain.add ChatwootDequeuedLogger
    end
  end

  # skip the default start stop logging
  if Rails.env.production?
    config.logger.formatter = Sidekiq::Logger::Formatters::JSON.new
    config[:skip_default_job_logging] = true
    config.logger.level = Logger.const_get(ENV.fetch('LOG_LEVEL', 'info').upcase.to_s)
  end
end

# https://github.com/sidekiq-cron/sidekiq-cron
# Reduce poll interval for second-precision cron jobs. sidekiq-cron 2.x reads
# it from its own configuration and ignores Sidekiq::Options.
Sidekiq::Cron.configure { |config| config.cron_poll_interval = 10 }

Rails.application.reloader.to_prepare do
  # load_from_hash! upserts jobs from the YAML and removes any Redis-persisted
  # jobs that share the same source tag but are no longer in the file.
  # This ensures deleted schedule entries are cleaned up on deploy.
  #
  # Runs on EVERY Rails process boot (web, sidekiq server, console, rake) —
  # not only on `Sidekiq.server?`. Rolling deploys often restart web
  # containers while the sidekiq container survives untouched; a
  # server-only guard means new cron entries added to schedule.yml stay
  # missing from Redis until the sidekiq container itself restarts. Real
  # incident: the `super_admin_health_score_daily_snapshot_job` cron was
  # added in commit 6248fb2ee (25/05/2026), ran once the next day, and
  # then silently sat unregistered for ~2.5 months because deploys never
  # bounced the sidekiq container. Loading from any process is safe:
  # Redis is shared, the operation is idempotent, and only sidekiq server
  # actually executes the crons.
  #
  # Boot contexts without Redis (assets:precompile inside the Docker image
  # build, static analysis, some CI stages) must not fail — cron
  # registration is a "when Redis happens to be here" concern, not a hard
  # prerequisite for booting Rails. Rescue the connection errors and log
  # a single warning so anyone reading the container logs sees why the
  # step was skipped.
  if File.exist?(schedule_file)
    begin
      schedule = YAML.load_file(schedule_file)

      # Cron entries removed from schedule.yml but possibly still in Redis
      # with source:'dynamic' (predating the source tag). load_from_hash!
      # only cleans up source:'schedule' entries, so these need explicit removal.
      # Remove names from this list once they've been through a deploy cycle.
      %w[bulk_auto_assignment_job].each { |name| Sidekiq::Cron::Job.destroy(name) }

      Sidekiq::Cron::Job.load_from_hash!(schedule, source: 'schedule')
    rescue Redis::CannotConnectError, RedisClient::CannotConnectError => e
      Rails.logger.warn "[sidekiq-cron] Skipped cron registration on boot — Redis unreachable (#{e.class}: #{e.message})"
    end
  end
end
