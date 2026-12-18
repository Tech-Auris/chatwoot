# Free × Padrão for Auris Agents: the one place that says what each plan gets.
# Padrão is an account with `erp_enabled` (the Prontuário flag); while that
# column does not exist, every account is Free. Every plan check, in the API
# and in the config sent to the page, goes through here.
module VirtualClinic::Plan
  # The features locked on Free (shown with a padlock, refused by the API).
  STANDARD_FEATURES = %w[
    memory_edit history_search pin_chart routines tasks clinic_skills clinic_agents rooms write_actions
  ].freeze

  def self.standard?(account)
    account.has_attribute?(:erp_enabled) && account[:erp_enabled] == true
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
