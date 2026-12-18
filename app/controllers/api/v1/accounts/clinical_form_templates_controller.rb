# Configurações › Clínica › Modelos do prontuário (Padrão plan): the templates the professionals
# write the medical record with. Administrators and managers create and edit them; a template is
# never deleted, only deactivated (the entries keep a copy of their fields anyway).
class Api::V1::Accounts::ClinicalFormTemplatesController < Api::V1::Accounts::BaseController
  before_action :fetch_template, only: :update
  before_action -> { authorize(@template || ClinicalFormTemplate) }

  def index
    render json: { payload: Current.account.clinical_form_templates.order(:kind, :name).map { |template| template_json(template) } }
  end

  def create
    template = Current.account.clinical_form_templates.create!(template_params)
    render json: { payload: template_json(template) }
  end

  def update
    @template.update!(template_params)
    render json: { payload: template_json(@template) }
  end

  private

  def fetch_template
    @template = Current.account.clinical_form_templates.find(params[:id])
  end

  def template_params
    params.permit(:name, :kind, :body, :active, fields: [:key, :label, :type, { options: [] }])
  end

  def template_json(template)
    template.slice(:id, :name, :kind, :fields, :body, :active)
  end
end
