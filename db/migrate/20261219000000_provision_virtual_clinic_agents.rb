# Clara, Helena and Luciano become rows of every account with Auris Agents,
# with the names and on/off the clinic gave them in the editor, and get their
# Auris skills (the tools they already had in personas.yml), so they answer as
# before. It runs after every Auris Agents migration (columns included, such as
# the agents' `title`), since the provisioner uses the current models. Idempotent.
class ProvisionVirtualClinicAgents < ActiveRecord::Migration[7.1]
  def up
    VirtualClinicAgent.reset_column_information
    Account.where(virtual_clinic_enabled: true).find_each { |account| VirtualClinic::AgentProvisioner.ensure!(account) }
  end

  def down; end
end
