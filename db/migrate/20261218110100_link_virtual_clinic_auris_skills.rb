# Clara, Helena and Luciano get their Auris skills (the tools they already
# had in personas.yml), so they answer as before. Idempotent.
class LinkVirtualClinicAurisSkills < ActiveRecord::Migration[7.1]
  def up
    Account.where(virtual_clinic_enabled: true).find_each { |account| VirtualClinic::AgentProvisioner.ensure!(account) }
  end

  def down; end
end
