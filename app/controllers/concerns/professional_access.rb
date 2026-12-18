# The professional login (AccountUser role `professional`) reaches only their own agenda and
# patients: every account endpoint answers 403 to them unless the controller lists the action with
# `allow_professional`, and those actions scope what they read and change to the professional.
# Being an allowlist, a new endpoint stays closed to professionals until it opts in.
module ProfessionalAccess
  extend ActiveSupport::Concern

  included do
    class_attribute :professional_actions, instance_writer: false, default: []
    before_action :ensure_professional_access
  end

  class_methods do
    def allow_professional(*actions)
      self.professional_actions = actions.map(&:to_s)
    end
  end

  private

  def ensure_professional_access
    return unless Current.account_user&.professional?
    return if professional_actions.include?(action_name)

    render json: { error: I18n.t('errors.professional.forbidden') }, status: :forbidden
  end

  def current_professional
    Current.account_user&.linked_professional
  end
end
