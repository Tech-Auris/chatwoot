# What the AI team raised its hand for (VirtualClinic::AlertChecker), for
# administrators and managers (only the teammates their access profile lets
# them talk to), plus each one's own summaries. Opening an
# alert on the map acknowledges it.
class Api::V2::Accounts::VirtualClinic::AlertsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  SHOWN = 20

  before_action { authorize :virtual_clinic, :ai_team_manager? }

  def index
    alerts = visible_alerts.order(created_at: :desc).limit(SHOWN)
    render json: { alerts: alerts.map(&:push_event_data), counts: ::VirtualClinic::AlertBroadcast.counts(Current.account, Current.user) }
  end

  def acknowledge
    visible_alerts.where(persona: params.require(:persona)).find_each do |alert|
      alert.update!(acknowledged_at: Time.current)
    end
    ::VirtualClinic::AlertBroadcast.new(Current.account).perform
    head :ok
  end

  private

  # Only the teammates the access profile lets this member talk to.
  def visible_alerts
    personas = ::VirtualClinic::AlertBroadcast.personas(Current.account, Current.user)
    Current.account.virtual_clinic_alerts.open.seen_by(Current.user).where(persona: personas)
  end
end
