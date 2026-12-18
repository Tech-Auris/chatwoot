# The electronic medical record of the professional login (Prontuário Auris, Padrão plan), from the
# patient page of Meus pacientes. Only professionals reach it: the reception, managers and
# administrators get 403 (ProfessionalAccess) and see only that entries exist (MedicalRecordsController).
#
# A professional reads the record of the patients they saw or wrote in, or of every patient when the
# clinic allows it (Professional#medical_record_patients): the finalized entries and their own
# drafts. Each opening goes to the change history as a `view` of the patient. They write drafts from
# a template, finalize them (then immutable) and correct finalized entries with addenda.
class Api::V1::Accounts::ClinicalRecordsController < Api::V1::Accounts::BaseController
  include ProfessionalOnly

  allow_professional :index, :create, :update, :destroy, :finalize, :addendum
  skip_after_action :mask_contact_pii
  before_action :ensure_padrao_plan
  before_action :fetch_draft, only: %i[update destroy finalize]

  # GET ?patient_id=: the patient's entries, newest first, and the templates to start a new one.
  def index
    patient = patients.find(params.require(:patient_id))
    records = patient.clinical_records.visible_to(current_professional).timeline.includes(:professional, addenda: :professional)
    patient.record_activity('view')
    render json: { payload: records.map { |record| record_json(record) }, templates: templates_json }
  end

  # POST { patient_id, template_id, appointment_id? }: a new draft from the template.
  def create
    patient = patients.find(params.require(:patient_id))
    template = Current.account.clinical_form_templates.active.find(params.require(:template_id))
    record = Current.account.clinical_records.new(
      patient: patient, professional: current_professional, appointment: appointment_for(patient), template: template,
      kind: template.kind, title: template.name, fields: template.fields
    )
    record.data = { text: template.render_body(patient: patient, professional: current_professional) }
    record.save!
    render json: { payload: record_json(record) }
  end

  # PATCH { data: { answers, text, diagnoses } }: the author's draft.
  def update
    @record.update!(data: data_params.to_h)
    render json: { payload: record_json(@record) }
  end

  def destroy
    @record.destroy!
    head :ok
  end

  def finalize
    @record.finalize!
    render json: { payload: record_json(@record) }
  end

  # POST { content }: a correction to a finalized entry, by a professional who reads it.
  def addendum
    record = Current.account.clinical_records.finalized.where(patient_id: patients.select(:id)).find(params[:id])
    record.addenda.create!(account: Current.account, professional: current_professional, content: params.require(:content).to_s.strip)
    render json: { payload: record_json(record.reload) }
  end

  private

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def patients
    current_professional.medical_record_patients
  end

  def fetch_draft
    @record = Current.account.clinical_records.draft.where(professional_id: current_professional.id).find(params[:id])
  end

  # Only one of the professional's own appointments with this patient.
  def appointment_for(patient)
    return if params[:appointment_id].blank?

    Current.account.appointments.where(professional_id: current_professional.id, contact_id: patient.contact_id).find(params[:appointment_id])
  end

  def data_params
    params.require(:data).permit(:text, answers: {}, diagnoses: %i[code description])
  end

  def templates_json
    Current.account.clinical_form_templates.active.order(:kind, :name).map { |template| template.slice(:id, :name, :kind) }
  end

  def record_json(record)
    record.slice(:id, :kind, :title, :status, :fields, :appointment_id, :answers, :text, :diagnoses).merge(
      professional_name: record.professional.name, own: record.professional_id == current_professional.id,
      created_at: record.created_at.iso8601, finalized_at: record.finalized_at&.iso8601,
      addenda: record.addenda.map do |addendum|
        { id: addendum.id, content: addendum.content, professional_name: addendum.professional.name, created_at: addendum.created_at.iso8601 }
      end
    )
  end
end
