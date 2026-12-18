# Refuses a Padrão-only feature of Auris Agents on a Free account with
# 403 `plan_required` (see VirtualClinic::Plan).
module VirtualClinicPlanGate
  extend ActiveSupport::Concern

  private

  def require_plan!(feature)
    return if ::VirtualClinic::Plan.allows?(Current.account, feature)

    render json: { error: 'plan_required', feature: feature }, status: :forbidden
  end
end
