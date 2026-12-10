# Creates and edits one account's prompts, special scenarios, resources and
# reminder settings for the MCP Auris admin tools (see EditsController). No
# deletion: that stays on the Super Admin screen.
class Api::V1::AurisAdmin::AccountRecordsController < Api::V1::AurisAdmin::EditsController
  before_action :set_account

  def create
    save_record(records.new)
  end

  def update
    save_record(records.find(params[:id]))
  end

  private

  def set_account
    @account = Account.find(params[:account_id])
  end

  def save_record(record)
    record.assign_attributes(record_params)
    prepare(record)
    return render_errors(record.errors.full_messages) unless record.valid?

    changes = record.changes.except('account_id')
    record.save! unless dry_run?
    render_changes("#{record.class.name}=#{record.id || 'new'} of account=#{@account.id}", changes, id: record.id)
  end

  def prepare(_record); end
end
