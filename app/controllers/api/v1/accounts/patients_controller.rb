# The clinic's patients (Patient). The contact screen lists a contact's patients with
# `contact_id`; n8n and the team find a patient by the whole CPF or by the name with `q`.
# A member without access to the patient data gets them masked (MasksContactPii) and can
# only change the health insurance and the ERP id.
class Api::V1::Accounts::PatientsController < Api::V1::Accounts::BaseController
  PII_FIELDS = %w[name phone_number email cpf birth_date patient_notes contact_id].freeze
  MAX_RESULTS = 100

  before_action :fetch_patient, only: [:show, :update, :destroy]
  before_action :ensure_pii_untouched, only: [:create, :update, :destroy]

  def index
    @patients = Current.account.patients.ordered.limit(MAX_RESULTS)
    @patients = @patients.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    @patients = search(@patients) if params[:q].present?
  end

  def show; end

  def create
    @patient = Current.account.patients.create!(patient_params)
  end

  def update
    @patient.update!(patient_params)
  end

  def destroy
    @patient.destroy!
    head :ok
  end

  private

  def fetch_patient
    @patient = Current.account.patients.find(params[:id])
  end

  def search(patients)
    cpf = Contacts::PiiSearch.cpf(params[:q])
    return patients.where(cpf: cpf) if cpf

    patients.where('patients.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].strip)}%")
  end

  def patient_params
    params.permit(:name, :phone_number, :email, :cpf, :birth_date, :health_insurance, :erp_patient_id, :patient_notes, :contact_id)
  end

  def ensure_pii_untouched
    return unless contact_pii_restricted?
    return unless action_name != 'update' || params.keys.intersect?(PII_FIELDS)

    render json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden
  end
end
