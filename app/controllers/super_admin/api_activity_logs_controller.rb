# Operations → "Alterações via API": what super admins changed in the
# accounts through the API (the MCP Auris admin tools), newest first, with who
# did it and the before → after recorded in the account's ActivityLog.
class SuperAdmin::ApiActivityLogsController < SuperAdmin::ApplicationController
  PER_PAGE = 50

  def index
    logs = ActivityLog.where(source: 'api', actor_type: 'SuperAdmin').recent_first
    logs = logs.where(account_id: params[:account_id]) if params[:account_id].present?
    @logs = logs.page(params[:page]).per(PER_PAGE)
    @account_names = Account.where(id: @logs.map(&:account_id)).pluck(:id, :name).to_h
  end
end
