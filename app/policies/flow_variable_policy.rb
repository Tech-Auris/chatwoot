# Same audience as the flows: administrators and managers.
class FlowVariablePolicy < ApplicationPolicy
  %i[index? create? update? destroy?].each do |action|
    define_method(action) { @account_user.administrator? || @account_user.manager? }
  end
end
