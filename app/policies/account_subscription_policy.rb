# Settings → Minha assinatura. The clinic owner joins their account as a
# manager (Auris is the administrator), so both roles see it; agents do not.
class AccountSubscriptionPolicy < ApplicationPolicy
  def show?
    @account_user.administrator? || @account_user.manager?
  end

  alias catalog? show?
  alias preview? show?
  alias create_order? show?
  alias order_status? show?
  alias token_card? show?
end
