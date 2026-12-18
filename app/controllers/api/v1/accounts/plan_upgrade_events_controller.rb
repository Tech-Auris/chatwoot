# Records a click on a padlock or on "Contratar o Prontuário Auris" (see PlanUpgradeEvent).
# Only Free accounts: an account already on the Padrão plan has nothing to upgrade to.
class Api::V1::Accounts::PlanUpgradeEventsController < Api::V1::Accounts::BaseController
  def create
    authorize PlanUpgradeEvent
    return render json: { error: I18n.t('plan_upgrade.errors.already_padrao') }, status: :unprocessable_entity if Current.account.erp_enabled?

    event = Current.account.plan_upgrade_events.create!(user: Current.user, **event_params)
    render json: { id: event.id }, status: :created
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def event_params
    params.permit(:kind, :screen).to_h.symbolize_keys
  end
end
