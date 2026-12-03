class Api::V1::ProfilesController < Api::BaseController
  before_action :set_user

  def show; end

  def update
    return render_could_not_create_error('Invalid current password') unless current_password_verified?

    @user.update!(password_params.except(:current_password)) if password_params[:password].present?

    @user.assign_attributes(profile_params.except(:ui_settings))
    merge_ui_settings if profile_params.key?(:ui_settings)
    @user.custom_attributes.merge!(custom_attributes_params)
    @user.save!
  end

  def avatar
    @user.avatar.attachment.destroy! if @user.avatar.attached?
    @user.reload
  end

  def auto_offline
    @user.account_users.find_by!(account_id: auto_offline_params[:account_id]).update!(auto_offline: auto_offline_params[:auto_offline] || false)
  end

  def availability
    @user.account_users.find_by!(account_id: availability_params[:account_id]).update!(availability: availability_params[:availability])

    Rails.configuration.dispatcher.dispatch(Events::Types::ACCOUNT_PRESENCE_UPDATED, Time.zone.now, account_id: availability_params[:account_id],
                                                                                                    user_id: @current_user.id,
                                                                                                    status: availability_params[:availability])
  end

  def set_active_account
    @user.account_users.find_by(account_id: profile_params[:account_id]).update!(active_at: Time.now.utc)
    head :ok
  end

  def resend_confirmation
    @user.send_confirmation_instructions unless @user.confirmed?
    head :ok
  end

  def reset_access_token
    @user.access_token.regenerate_token
    @user.reload
  end

  def dismiss_release
    tag = params[:tag].to_s
    return render_could_not_create_error('Missing release tag') if tag.blank?

    @user.update!(last_seen_release_tag: tag)
    head :ok
  end

  private

  def set_user
    @user = current_user
  end

  # The page sends every UI setting it knows: a tab opened before a setting
  # was saved elsewhere would wipe it, so the sent ones go over the saved ones.
  def merge_ui_settings
    saved = @user.ui_settings || {}
    sent = profile_params[:ui_settings].to_h
    log_dropped_avatar(saved, sent)
    @user.ui_settings = saved.merge(sent)
  end

  # Temporary: which page still sends the settings without the Clínica
  # virtual avatar (it used to erase it).
  def log_dropped_avatar(saved, sent)
    return unless saved.key?('virtual_clinic_avatar') && !sent.key?('virtual_clinic_avatar')

    Rails.logger.warn("[ui_settings] avatar left out user=#{@user.id} keys=#{sent.keys.sort.join(',')} " \
                      "referer=#{request.referer} agent=#{request.user_agent}")
  end

  def current_password_verified?
    return true unless password_params[:password].present? || email_change_requested?

    @user.valid_password?(password_params[:current_password])
  end

  def email_change_requested?
    profile_params[:email].present? && profile_params[:email].to_s.strip.downcase != @user.email.downcase
  end

  def availability_params
    params.require(:profile).permit(:account_id, :availability)
  end

  def auto_offline_params
    params.require(:profile).permit(:account_id, :auto_offline)
  end

  def profile_params
    params.require(:profile).permit(
      :email,
      :name,
      :display_name,
      :avatar,
      :message_signature,
      :account_id,
      ui_settings: {}
    )
  end

  def custom_attributes_params
    params.require(:profile).permit(:phone_number)
  end

  def password_params
    params.require(:profile).permit(
      :current_password,
      :password,
      :password_confirmation
    )
  end
end
