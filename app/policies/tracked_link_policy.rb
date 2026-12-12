# Trackable WhatsApp links live in Configurações → Pixel e Dados and are an
# account administrator setting.
class TrackedLinkPolicy < ApplicationPolicy
  def index?
    @account_user.administrator?
  end

  def create?
    @account_user.administrator?
  end

  def update?
    @account_user.administrator?
  end

  def destroy?
    @account_user.administrator?
  end
end
