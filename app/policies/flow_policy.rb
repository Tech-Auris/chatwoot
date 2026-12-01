# Same audience as the Automations: administrators and managers.
class FlowPolicy < ApplicationPolicy
  %i[index? show? create? update? destroy? import? templates? export? duplicate? publish? validate? test? stop_executions?
     attachments? run_now? archive? unarchive? assistant?].each do |action|
    define_method(action) { admin_or_manager? }
  end

  private

  def admin_or_manager?
    @account_user.administrator? || @account_user.manager?
  end
end
