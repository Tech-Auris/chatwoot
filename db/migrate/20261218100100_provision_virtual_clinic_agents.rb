# Clara, Helena and Luciano become rows of every account with Auris Agents, with
# the names and on/off the clinic gave them in the editor. Idempotent.
class ProvisionVirtualClinicAgents < ActiveRecord::Migration[7.1]
  def up
    Account.where(virtual_clinic_enabled: true).find_each { |account| VirtualClinic::AgentProvisioner.ensure!(account) }
  end

  def down; end
end
