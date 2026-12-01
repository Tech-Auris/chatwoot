module FeatureAccessHelpers
  # Turns a capability off for members of `role` without a profile, keeping the rest of the catalog.
  def deny_capability_by_default(capability, role: :agent)
    config = FeatureAccess::CAPABILITIES.fetch(capability).merge("#{role}_default": false)
    stub_const('FeatureAccess::CAPABILITIES', FeatureAccess::CAPABILITIES.merge(capability => config))
  end
end

RSpec.configure do |config|
  config.include FeatureAccessHelpers
end
