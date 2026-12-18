# Meus pacientes of the professional login: the patients whose medical record they read
# (Professional#medical_record_patients: the ones with an appointment with them by default), read
# only. `show` brings the registration data and the history of appointments with this professional
# only. The patient data go unmasked: they are the professional's own patients.
class Api::V1::Accounts::MyPatientsController < Api::V1::Accounts::BaseController
  include ProfessionalOnly

  PER_PAGE = 25

  allow_professional :index, :show
  skip_after_action :mask_contact_pii

  def index
    patients = searched(own_patients)
    page = [params[:page].to_i, 1].max
    last_visits = own_appointments.group(:contact_id).maximum(:scheduled_for)
    render json: {
      meta: { count: patients.count, current_page: page, per_page: PER_PAGE },
      payload: patients.ordered.offset((page - 1) * PER_PAGE).limit(PER_PAGE).map do |patient|
        patient_json(patient).merge(last_appointment_at: last_visits[patient.contact_id]&.iso8601)
      end
    }
  end

  def show
    patient = own_patients.find(params[:id])
    history = own_appointments.where(contact_id: patient.contact_id).includes(:clinic_unit).order(scheduled_for: :desc)
    render json: { payload: patient_json(patient).merge(appointments: history.map { |appointment| appointment_json(appointment) }) }
  end

  private

  def searched(patients)
    return patients if params[:q].blank?

    patients.where('patients.full_name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%")
  end

  def own_appointments
    Current.account.appointments.where(professional_id: current_professional.id)
  end

  # The ones they saw, or every patient when the clinic lets them read every medical record.
  def own_patients
    current_professional.medical_record_patients
  end

  def patient_json(patient)
    patient.slice(:id, :full_name, :social_name, :cpf, :phone_number, :email, :health_insurance, :sex,
                  :alerts).merge(display_name: patient.display_name)
           .merge(birth_date: patient.birth_date&.iso8601)
  end

  def appointment_json(appointment)
    {
      id: appointment.id, status: appointment.status, starts_at: appointment.scheduled_for&.iso8601,
      procedure_name: appointment.procedure_name, clinic_unit_name: appointment.clinic_unit&.name
    }
  end
end
