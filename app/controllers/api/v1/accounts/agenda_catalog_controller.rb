# GET /agenda/catalog: the clinic's units, professionals, procedures and insurers in one answer,
# for the Agenda Agent's prompt (Agenda::CatalogService). Optional `clinic_unit_id`, `q` (a name,
# accents ignored) and `include_inactive`. Padrão plan only (NativeAppointmentPolicy).
class Api::V1::Accounts::AgendaCatalogController < Api::V1::Accounts::BaseController
  include NativeAgenda

  include RequiresCapability
  requires_capability 'module.erp_agenda'

  before_action -> { authorize_native(Appointment, :create?) }

  def show
    render json: Agenda::CatalogService.new(account: Current.account, clinic_unit_id: params[:clinic_unit_id], q: params[:q],
                                            include_inactive: ActiveModel::Type::Boolean.new.cast(params[:include_inactive])).perform
  end
end
