# Undoes Flows::AutomationMigrator for an account whose flow builder was turned off: each
# migrated rule gets back what it was (from `flow_backup`) and runs as an Automation again,
# waits already armed on it included, and the flow made from it is deleted (as from the
# Fluxos screen, so changes made in it since are gone). Rules without a backup (migrated
# before backups existed) are left as they are and reported.
class Flows::AutomationRestorer
  def initialize(account)
    @account = account
  end

  def perform
    raise ArgumentError, 'turn the flow builder off for the account first' if @account.feature_flow_builder?

    report = { restored: [], skipped: [] }
    @account.automation_rules.where.not(flow_id: nil).find_each do |rule|
      next report[:skipped] << { rule_id: rule.id, flow_id: rule.flow_id, reason: 'no backup' } if rule.flow_backup.blank?

      report[:restored] << restore(rule)
    end
    report
  end

  private

  def restore(rule)
    flow_id = rule.flow_id
    AutomationRule.transaction do
      rule.update_columns(rule.flow_backup.slice(*Flows::AutomationMigrator::BACKUP_ATTRIBUTES) # rubocop:disable Rails/SkipsModelValidations
                              .merge('flow_id' => nil, 'flow_backup' => nil, 'updated_at' => Time.current))
      # Unlinked first: deleting the flow drops its trigger rule, which must not be this one.
      Flow.find_by(id: flow_id)&.update!(deleted_at: Time.current, status: :paused)
    end
    { rule_id: rule.id, flow_id: flow_id, name: rule.name }
  end
end
