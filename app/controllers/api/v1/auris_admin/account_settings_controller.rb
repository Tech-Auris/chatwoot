# Edits the follow-up and the AI setup of one account for the MCP Auris admin
# tools (see EditsController), with the same conversion as the Super Admin form
# (SuperAdmin::AccountSetup). Only the keys sent change; the others keep their
# stored value.
class Api::V1::AurisAdmin::AccountSettingsController < Api::V1::AurisAdmin::EditsController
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
    return render_errors(@account.errors.full_messages) unless @account.valid?

    @account.save! unless dry_run?
    render_changes("#{field} of account=#{@account.id}", changes)
  end
end
