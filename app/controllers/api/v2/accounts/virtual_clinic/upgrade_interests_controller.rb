# "Contratar" on a padlocked Auris Agents feature: registers the interest in
# the Padrão plan (no payment), in the audit trail.
class Api::V2::Accounts::VirtualClinic::UpgradeInterestsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'

  def create
    authorize :virtual_clinic, :show?
    feature = params.require(:feature).to_s
    raise ActionController::BadRequest, 'Unknown feature' unless ::VirtualClinic::Plan::STANDARD_FEATURES.include?(feature)

    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'upgrade_interest', details: { feature: feature })
    head :ok
  end
end
