# The clinic's patients (Patient). Prontuário → Pacientes lists them with filters, a page at a
# time; the contact screen gets its patient with `contact_id` (open to members without the menu,
# like the contact panel). n8n and the team find a patient with `q`: the name, or the whole CPF,
# phone, e-mail or ERP id. Fields go in and out with the Supabase `patient` names ("e-mail",
# "patient_id_ERP", idioma = the contact's language), so the flows keep their field names.
# A member without access to the patient data gets them masked (MasksContactPii), can only change
# the health insurance and the ERP id, and cannot filter by the birthday month.
# On the Prontuário Auris (Padrão plan) the patient also takes the medical record fields, the CPF
# is unique (a repeated one answers 409 with the patient that holds it, so n8n reuses it) and two
# patients can be merged; a patient with appointments can't be deleted there.
class Api::V1::Accounts::PatientsController < Api::V1::Accounts::BaseController
  include RequiresCapability

  PII_FIELDS = %w[full_name phone_number e-mail cpf birth_date info contact_id social_name zip_code street address_number complement
                  neighborhood city state alerts other_id].freeze
  PER_PAGE = 25
  MAX_PER_PAGE = 100

  requires_capability 'module.patients', only: :index, unless: -> { params[:contact_id].present? }
  before_action :fetch_patient, only: [:show, :update, :destroy, :merge]
  before_action :ensure_pii_untouched, only: [:create, :update, :destroy, :merge]
  before_action :ensure_padrao_plan, only: :merge
  rescue_from ActiveRecord::RecordInvalid, with: :render_cpf_conflict

  def index
    patients = filter(Current.account.patients)
    @count = patients.count
    @current_page = [params[:page].to_i, 1].max
    @patients = sort(patients).includes(:contact).offset((@current_page - 1) * per_page).limit(per_page)
    @health_insurances = Current.account.patients.where.not(health_insurance: [nil, '']).distinct.order(:health_insurance)
                                .pluck(:health_insurance)
  end

  def show; end

  def create
    @patient = Current.account.patients.create!(patient_params)
  end

  def update
    @patient.update!(patient_params)
  end

  def destroy
    return head :ok if @patient.destroy

    render json: { message: @patient.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  # The patient with the oldest record is kept (Patients::MergeService); answers with it.
  def merge
    @patient = Patients::MergeService.new(@patient, Current.account.patients.find(params[:other_id])).perform
    render :show
  end

  private

  def fetch_patient
    @patient = Current.account.patients.find(params[:id])
  end

  def filter(patients)
    patients = patients.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    patients = search(patients) if params[:q].present?
    patients = patients.where(health_insurance: params[:health_insurance]) if params[:health_insurance].present?
    patients = birthdays(patients) if params[:birthday_month].present? && !contact_pii_restricted?
    by_link(patients)
  end

  def by_link(patients)
    case params[:link]
    when 'linked' then patients.where.not(contact_id: nil)
    when 'unlinked' then patients.where(contact_id: nil)
    else patients
    end
  end

  # The name in part; the CPF, phone, e-mail and ERP id only whole (the restricted user's rule).
  # 11 digits may be a CPF or a phone with the area code, so both are tried.
  def search(patients)
    query = params[:q].to_s.strip
    patients.where('patients.full_name ILIKE :name OR patients.cpf = :cpf OR LOWER(patients.email) = :email ' \
                   'OR patients.phone_number IN (:phones) OR patients.patient_id_erp = :query',
                   name: "%#{ActiveRecord::Base.sanitize_sql_like(query)}%", cpf: Contacts::PiiSearch.cpf(query).to_s,
                   email: query.downcase, phones: Contacts::PiiSearch.phones(query), query: query)
  end

  def birthdays(patients)
    patients.where('EXTRACT(MONTH FROM patients.birth_date) = ?', params[:birthday_month].to_i)
  end

  def sort(patients)
    case params[:sort]
    when 'recent' then patients.order(created_at: :desc, id: :desc)
    when 'birthday' then patients.order(Arel.sql('EXTRACT(DAY FROM patients.birth_date) NULLS LAST'), :name, :id)
    else patients.ordered
    end
  end

  def per_page
    params[:per_page].present? ? params[:per_page].to_i.clamp(1, MAX_PER_PAGE) : PER_PAGE
  end

  def patient_params
    attributes = params.permit(:full_name, :phone_number, :'e-mail', :cpf, :birth_date, :health_insurance, :patient_id_ERP, :info,
                               :idioma, :contact_id)
    attributes[:email] = attributes.delete(:'e-mail') if attributes.key?(:'e-mail')
    attributes[:patient_id_erp] = attributes.delete(:patient_id_ERP) if attributes.key?(:patient_id_ERP)
    attributes.merge!(params.permit(*Patient::MEDICAL_RECORD_FIELDS)) if Current.account.erp_enabled?
    attributes
  end

  # A CPF already held by another patient (Padrão plan): 409 with that patient, any other error as usual.
  def render_cpf_conflict(exception)
    duplicate = exception.record.is_a?(Patient) && exception.record.errors.of_kind?(:cpf, :taken) && exception.record.cpf_duplicate
    return render_record_invalid(exception) unless duplicate

    render json: { error: I18n.t('errors.patients.cpf.taken'), patient_id: duplicate.id, contact_id: duplicate.contact_id }, status: :conflict
  end

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def ensure_pii_untouched
    return unless contact_pii_restricted?
    return unless action_name != 'update' || params.keys.intersect?(PII_FIELDS)

    render json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden
  end
end
