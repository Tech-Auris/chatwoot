# Refusing new logins is not enough: a dashboard session lasts for weeks. This
# ends the sessions of whoever let the MFA setup window run out. API access
# tokens are left alone, so integrations keep working.
class Mfa::EnforceDeadlineJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    return unless Chatwoot.mfa_enabled?

    candidates.find_each do |user|
      next unless Mfa::EnforcementService.new(user: user).overdue?

      user.update_column(:tokens, {}) # rubocop:disable Rails/SkipsModelValidations
      user.user_sessions.destroy_all
    end
  end

  private

  def candidates
    User.where(otp_required_for_login: false).where(type: 'SuperAdmin')
        .or(User.where(otp_required_for_login: false, id: AccountUser.administrator.select(:user_id)))
  end
end
