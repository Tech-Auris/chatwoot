# MFA is mandatory for super admins and account administrators. They get a
# window to set it up, counted from `users.mfa_required_since`; once it is over
# they can no longer sign in until a super admin grants a new window.
class Mfa::EnforcementService
  GRACE_PERIOD = 7.days

  pattr_initialize [:user!]

  def required?
    return false unless Chatwoot.mfa_enabled?

    user.type == 'SuperAdmin' || user.account_users.administrator.exists?
  end

  # nil when there is nothing pending. Starts the window the first time it is asked.
  def setup_deadline
    unless required? && !user.mfa_enabled?
      stamp(nil) if user.mfa_required_since
      return
    end

    stamp(Time.current) unless user.mfa_required_since
    user.mfa_required_since + GRACE_PERIOD
  end

  def overdue?
    setup_deadline&.past? || false
  end

  def restart_grace_period!
    stamp(Time.current)
  end

  private

  # update_column: bookkeeping only, it must not run user callbacks nor show up in the activity log.
  def stamp(time)
    user.update_column(:mfa_required_since, time) # rubocop:disable Rails/SkipsModelValidations
  end
end
