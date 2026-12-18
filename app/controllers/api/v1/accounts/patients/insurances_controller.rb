# A patient's insurance cards (Prontuário Auris, Padrão plan only). The insurer and plan come from
# the clinic's registry; a member without access to the patient data can only list them.
class Api::V1::Accounts::Patients::InsurancesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.patients'
  before_action :ensure_padrao_plan
  before_action :fetch_patient
  before_action :ensure_pii_access, except: :index
  before_action :fetch_insurance, only: %i[update destroy]

  # Also lists the clinic's active insurers and plans, for the card form.
  def index
    @insurances = @patient.insurances.includes(:insurer, :insurance_plan)
    @insurers = ClinicInsurer.active.joins(:clinic_unit).where(clinic_units: { account_id: Current.account.id })
                             .includes(:clinic_unit, :plans).order(:name)
  end

  def create
    @insurance = @patient.insurances.create!(insurance_params)
    render :show
  end

  def update
    @insurance.update!(insurance_params)
    render :show
  end

  def destroy
    @insurance.destroy!
    head :ok
  end

  private

  def fetch_patient
    @patient = Current.account.patients.find(params[:patient_id])
  end

  def fetch_insurance
    @insurance = @patient.insurances.find(params[:id])
  end

  def insurance_params
    params.permit(:insurer_id, :insurance_plan_id, :card_number, :card_valid_until, :holder_name, :primary)
  end

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def ensure_pii_access
    render json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden if contact_pii_restricted?
  end
end
