# Records of one clinic unit (insurers, payment methods, price tables): readable by every member
# and editable by administrators and managers, like the unit itself (ClinicUnitPolicy). Records are
# deactivated, never deleted; `?active=true` lists only the active ones.
class Api::V1::Accounts::ClinicUnits::BaseController < Api::V1::Accounts::BaseController
  before_action :fetch_unit
  before_action -> { authorize(@unit, action_name.in?(%w[index show]) ? :show? : :update?) }

  private

  def fetch_unit
    @unit = Current.account.clinic_units.find(params[:clinic_unit_id])
  end

  def filter_active(records)
    params[:active] == 'true' ? records.active : records
  end
end
