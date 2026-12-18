# Free × Padrão for Auris Agents: the one place that says what each plan gets.
# For now every account with the Clínica Virtual on (`virtual_clinic_enabled`)
# is Padrão: the ERP is a different module and has no say here. Every plan
# check, in the API and in the config sent to the page, goes through here.
module VirtualClinic::Plan
  # The features locked on Free (shown with a padlock, refused by the API).
  STANDARD_FEATURES = %w[
    memory_edit history_search pin_chart routines tasks clinic_skills clinic_agents channel_agents write_actions
  ].freeze

  def self.standard?(account)
    account.virtual_clinic_enabled?
  end

  def self.name(account)
    standard?(account) ? 'standard' : 'free'
  end

  def self.allows?(account, feature)
    raise ArgumentError, "Unknown feature #{feature}" unless STANDARD_FEATURES.include?(feature.to_s)

    standard?(account)
  end

  # `{ feature => locked? }`, for the page.
  def self.locks(account)
    STANDARD_FEATURES.index_with { |_feature| !standard?(account) }
  end
end
