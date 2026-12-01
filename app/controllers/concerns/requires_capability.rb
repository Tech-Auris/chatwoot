# Gates a controller (or some of its actions) behind a FeatureAccess capability, such as the
# menu of a module (`module.funnel`). A member without it gets 401; a request without a member
# (agent bot or platform token) is not gated.
module RequiresCapability
  extend ActiveSupport::Concern

  class_methods do
    # Exposed so specs can check that every route of a module declares its capability.
    def required_capabilities
      @required_capabilities ||= superclass.respond_to?(:required_capabilities) ? superclass.required_capabilities.dup : []
    end

    def requires_capability(capability, **)
      required_capabilities << capability
      before_action(**) { ensure_capability!(capability) }
    end
  end

  private

  def ensure_capability!(capability)
    raise Pundit::NotAuthorizedError unless capability_allowed?(capability)
  end

  def capability_allowed?(capability)
    Current.account_user.blank? || FeatureAccess.new(Current.account).allows?(Current.account_user, capability)
  end
end
