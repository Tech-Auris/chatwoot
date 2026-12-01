class ContactPolicy < ApplicationPolicy
  def index?
    true
  end

  def active?
    true
  end

  # Importing, exporting and deleting follow the member's access profile (FeatureAccess): by default
  # managers do them and agents don't. Exporting also requires seeing the patient data.
  def import?
    allows?('contacts.import')
  end

  def export?
    allows?('contacts.export')
  end

  # Same data, same gate — downloading the file must not be reachable by
  # someone who cannot ask for it by e-mail.
  def export_download?
    export?
  end

  def search?
    true
  end

  def filter?
    true
  end

  def update?
    true
  end

  def contactable_inboxes?
    true
  end

  def destroy_custom_attributes?
    true
  end

  def marketing_opt_out?
    true
  end

  def ai_status?
    true
  end

  def show?
    true
  end

  def create?
    true
  end

  def avatar?
    true
  end

  def sync_group?
    true
  end

  def destroy?
    allows?('contacts.delete')
  end

  private

  def allows?(capability)
    FeatureAccess.new(account).allows?(@account_user, capability)
  end
end
