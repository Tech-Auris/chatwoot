# Runs once, early on 15/12/2026 (see config/schedule.yml): freezes the
# Retrospectiva numbers of every participating account, overwriting the
# preview ones. One account at a time on purpose: the whole-year message
# queries are heavy, so they run off-peak and never in parallel.
class Retrospective::ComputeAllJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    return unless Date.current.year == Retrospective::Campaign::YEAR

    Account.find_each do |account|
      next unless account.feature_enabled?(Retrospective::Campaign::FEATURE)

      Retrospective::Campaign.new(account).compute!
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end
end
