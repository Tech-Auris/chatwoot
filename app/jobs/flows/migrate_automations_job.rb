# With the flow builder on, the Automations live in Fluxos: every standalone rule of the
# account becomes a flow (Flows::AutomationMigrator). Runs when the flag is turned on and
# when a standalone rule is created afterwards (API), so none is left behind.
class Flows::MigrateAutomationsJob < ApplicationJob
  queue_as :default

  def perform(account)
    return unless account.feature_flow_builder?

    report = Flows::AutomationMigrator.new(account).perform
    report[:skipped].each do |row|
      Rails.logger.warn("[Flows::MigrateAutomationsJob] account #{account.id}: rule #{row[:rule_id]} not migrated: #{row[:reason]}")
    end
  end
end
