# Same audience as the Automations: administrators and managers. The default
# "Atendimento" flow can be edited and paused but never deleted.
class FlowPolicy < ApplicationPolicy
  %i[index? show? create? update? import? templates? export? duplicate? publish? validate? test? stop_executions? attachments?].each do |action|
    define_method(action) { admin_or_manager? }
  end

  def destroy?
    admin_or_manager? && !(record.is_a?(Flow) && record.system?)
  end

  private

  def admin_or_manager?
    @account_user.administrator? || @account_user.manager?
  end
end
