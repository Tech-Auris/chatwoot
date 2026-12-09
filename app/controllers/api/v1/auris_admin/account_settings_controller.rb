# Edits the follow-up and the AI setup of one account for the MCP Auris admin
# tools, with the same conversion as the Super Admin form (SuperAdmin::AccountSetup).
# Personal access token only: the MCP OAuth token is refused on anything but GET.
#
# A dry run unless `dry_run: false` is sent: validates and answers with the
# before → after of each changed key, saving nothing. Only the keys sent change;
# the others keep their stored value. A save is recorded in the account's
# ActivityLog with source `api` and the super admin as the actor.
class Api::V1::AurisAdmin::AccountSettingsController < Api::V1::AurisAdmin::BaseController
  before_action :set_account

  def follow_up
    sent = params.require(:follow_up).to_unsafe_h
    stored = @account.follow_up || {}
    apply(:follow_up, SuperAdmin::AccountSetup.follow_up(ActionController::Parameters.new(stored.deep_merge(sent))))
  end

  def ai_config
    sent = params.require(:ai_config).to_unsafe_h
    stored = @account.ai_config
    apply(:ai_config, SuperAdmin::AccountSetup.ai_config(ActionController::Parameters.new((stored || {}).merge(sent)), stored))
  end

  private

  def set_account
    @account = Account.find(params[:id])
  end

  def apply(field, value)
    before = @account.public_send(field)
    @account.public_send("#{field}=", value) unless value.nil?
    changes = changed_keys(before, @account.public_send(field))
    return render(json: { errors: @account.errors.full_messages }, status: :unprocessable_entity) unless @account.valid?

    @account.save! unless dry_run?

    Rails.logger.info("[SuperAdminMcp] user=#{Current.user.id} dry_run=#{dry_run?} updated #{field} of account=#{@account.id} " \
                      "changes=#{changes.to_json}")
    render json: { dry_run: dry_run?, changes: changes }
  end

  def dry_run?
    ActiveModel::Type::Boolean.new.cast(params[:dry_run]) != false
  end

  def changed_keys(before, after)
    before ||= {}
    after ||= {}
    (before.keys | after.keys).each_with_object({}) do |key, changes|
      changes[key] = [before[key], after[key]] unless before[key] == after[key]
    end
  end
end
