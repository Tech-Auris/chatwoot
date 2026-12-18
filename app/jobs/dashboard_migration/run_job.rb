# Runs the Dashboard import of one account (dry-run or apply), reading the Dashboard DB through
# DASHBOARD_DB_URL, and stores the report on the run.
class DashboardMigration::RunJob < ApplicationJob
  queue_as :low

  def perform(run)
    data = DashboardMigration::Source.from_db(run.account_id)
    report = DashboardMigration::ImportService.new(account: run.account, data: data, apply: run.apply).perform
    run.update!(status: report.errors.any? ? 'failed' : 'done', report: report.to_h, error: report.errors.join("\n").presence)
  rescue StandardError => e
    run.update!(status: 'failed', error: "#{e.class.name}: #{e.message}")
  end
end
