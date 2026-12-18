# Creates the rows of Clara, Helena and Luciano for an account, copying the
# YAML config plus the name and on/off the clinic set in the editor. Rows that
# already exist are left as they are, so it runs any number of times.
class VirtualClinic::AgentProvisioner
  def self.ensure!(account)
    new(account).ensure!
  end

  def initialize(account)
    @account = account
  end

  def ensure!
    existing = @account.virtual_clinic_agents.pluck(:key)
    (VirtualClinic::Persona::KEYS - existing).each { |key| create(key) }
    @account.virtual_clinic_agents.reset
  end

  private

  def create(key)
    config = VirtualClinic::Persona::CONFIG.fetch(key)
    layout = @account.virtual_clinic_layout
    @account.virtual_clinic_agents.create!(
      key: key, origin: :auris, name: layout&.team_name(key) || config['default_name'],
      role: config['role'], scope: config['scope'], charts: config['charts'] == true,
      delegates_to: Array(config['delegates_to']), suggestions: Array(config['suggestions']),
      enabled: layout.nil? || layout.team_enabled?(key)
    )
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
