# Accounts that already had the flow builder on bring their Automations into Fluxos.
class MigrateAutomationsIntoFlows < ActiveRecord::Migration[7.1]
  def up
    Account.find_each do |account|
      Flows::MigrateAutomationsJob.perform_later(account) if account.feature_flow_builder?
    end
  end

  def down; end
end
