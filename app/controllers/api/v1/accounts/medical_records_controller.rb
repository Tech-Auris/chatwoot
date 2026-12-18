# Prontuário eletrônico for the reception, managers and administrators (Padrão plan): which patients
# have finalized entries, by whom and when, never the clinical content (only professionals read it,
# see ClinicalRecordsController). `q` filters by the patient's name and `patient_id` keeps one patient
# (the patient page). Patient names follow the PII masking of restricted members (the patient
# objects carry `type: 'patient'`).
class Api::V1::Accounts::MedicalRecordsController < Api::V1::Accounts::BaseController
  include RequiresCapability

  PER_PAGE = 25

  requires_capability 'module.patients'
  before_action :ensure_padrao_plan

  def index
    records = filtered_records
    page = [params[:page].to_i, 1].max
    render json: {
      meta: { count: records.count, current_page: page, per_page: PER_PAGE },
      payload: records.includes(:patient, :professional).order(finalized_at: :desc, id: :desc)
                      .offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |record| record_json(record) }
    }
  end

  private

  def filtered_records
    records = Current.account.clinical_records.finalized.joins(:patient)
    records = records.where(patient_id: params[:patient_id]) if params[:patient_id].present?
    return records if params[:q].blank?

    records.where('patients.full_name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%")
  end

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def record_json(record)
    {
      id: record.id, finalized_at: record.finalized_at.iso8601, professional_name: record.professional.name,
      patient: { type: 'patient', id: record.patient.id, full_name: record.patient.full_name, display_name: record.patient.display_name,
                 record_number: record.patient.record_number }
    }
  end
end
