# Opened from the account page with `account_id`; saving goes back to the account.
class SuperAdmin::AccountAiToolsController < SuperAdmin::ApplicationController
  private

  def new_resource(attributes = {})
    resource_class.new(attributes.presence || { account_id: params[:account_id] })
  end

  def after_resource_created_path(tool)
    [namespace, tool.account]
  end

  def after_resource_updated_path(tool)
    [namespace, tool.account]
  end

  def after_resource_destroyed_path(tool)
    [namespace, tool.account]
  end
end
