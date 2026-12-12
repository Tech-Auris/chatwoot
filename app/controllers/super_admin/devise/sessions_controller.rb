# frozen_string_literal: true

class SuperAdmin::Devise::SessionsController < Devise::SessionsController
  include SuperAdminHomeRedirect

  def new
    self.resource = resource_class.new(sign_in_params)
  end

  def create
    redirect_to(super_admin_session_path, flash: { error: @error_message }) && return unless valid_credentials?

    if Chatwoot.mfa_enabled? && @super_admin.mfa_enabled?
      session[:super_admin_pending_mfa_id] = @super_admin.id
      session[:super_admin_pending_mfa_at] = Time.current.to_i
      redirect_to super_admin_sessions_mfa_challenge_path and return
    end

    return refuse_overdue_mfa_setup if Mfa::EnforcementService.new(user: @super_admin).overdue?

    sign_in(:super_admin, @super_admin)
    flash.discard
    redirect_to super_admin_home_path_for(@super_admin)
  end

  def destroy
    sign_out
    flash.discard
    redirect_to '/'
  end

  private

  def refuse_overdue_mfa_setup
    redirect_to super_admin_session_path, flash: { error: I18n.t('errors.mfa.setup_overdue') }
  end

  def valid_credentials?
    @super_admin = SuperAdmin.find_by!(email: params[:super_admin][:email])
    raise StandardError, 'Invalid Password' unless @super_admin.valid_password?(params[:super_admin][:password])

    true
  rescue StandardError => e
    Rails.logger.error e.message
    @error_message = 'Invalid credentials. Please try again.'
    false
  end
end
