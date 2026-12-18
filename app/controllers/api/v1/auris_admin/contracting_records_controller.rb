# Read-only hiring records (terms acceptances, contracts, billing, timeline,
# reservations) for the MCP tools of the legal, sales and finance teams, by
# account or by proposal. Every read is written to CommercialRecordAccess
# before the answer goes out; if that write fails, the read is refused.
#
# Open to super admins only, with or without a restricted role; clinic users
# get 403. Only GET routes exist here.
class Api::V1::AurisAdmin::ContractingRecordsController < Api::BaseController
  before_action :ensure_records_access
  before_action :log_access!

  rescue_from ActiveRecord::RecordNotFound, with: -> { render json: { error: 'Registro não encontrado' }, status: :not_found }

  def search
    render json: Sales::Records::SearchService.new(params[:q]).perform
  end

  def legal
    render json: Sales::Records::LegalService.new(subject).perform
  end

  def terms_text
    render json: Sales::Records::TermsTextService.new(TermsAcceptance.find(params[:acceptance_id])).perform
  end

  def billing
    render json: Sales::Records::BillingService.new(subject).perform
  end

  def timeline
    render json: Sales::Records::TimelineService.new(subject).perform
  end

  def reservations
    render json: Sales::Records::ReservationsService.new(params.permit(:stage, :situation, :due_from, :due_to, :quote_id, :page)).perform
  rescue Date::Error
    render json: { error: 'Datas no formato AAAA-MM-DD' }, status: :unprocessable_entity
  end

  def proof_link
    acceptance = if params[:acceptance_id].present?
                   TermsAcceptance.find(params[:acceptance_id])
                 else
                   Sales::Records::AcceptanceProofService.default_acceptance(subject)
                 end
    return render json: { error: Sales::Records::LegalService::NO_ACCEPTANCE }, status: :not_found if acceptance.nil?
    return render json: { error: 'Aceite pendente ou cancelado não gera comprovante' }, status: :unprocessable_entity unless acceptance.status_signed?

    render json: download_link('acceptance_proof', acceptance.id).merge(acceptance_id: acceptance.id)
  end

  def contract_link
    contract = SalesContract.find(params[:contract_id])
    unless contract.status_signed? && contract.autentique_document_id.present?
      return render json: { error: 'Contrato sem PDF assinado' },
                    status: :unprocessable_entity
    end

    render json: download_link('contract_pdf', contract.id).merge(contract_id: contract.id)
  end

  private

  def ensure_records_access
    render json: { error: 'Only super admins can read this' }, status: :forbidden unless Current.user.is_a?(::SuperAdmin)
  end

  def subject
    @subject ||= Sales::Records::Subject.find(account_id: params[:account_id], quote_id: params[:quote_id])
  end

  def download_link(kind, record_id)
    CommercialRecordAccess.create!(access_attributes.merge(action: "#{kind}_link", record_type: kind, record_id: record_id))
    Sales::Records::DownloadLink.generate(user: Current.user, kind: kind, record_id: record_id, host: ENV.fetch('FRONTEND_URL', request.base_url))
  end

  def log_access!
    CommercialRecordAccess.create!(access_attributes.merge(action: action_name, record_type: record_type, record_id: record_id))
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.error("[Sales::Records] access log failed: #{e.class}")
    render json: { error: 'Não foi possível registrar a consulta; tente de novo' }, status: :service_unavailable
  end

  def access_attributes
    { user_id: Current.user.id, role: Current.user.super_admin_role, account_id: params[:account_id].presence,
      sales_quote_id: params[:quote_id].presence, ip_address: request.remote_ip }
  end

  def record_type
    return 'TermsAcceptance' if params[:acceptance_id].present?

    'SalesContract' if params[:contract_id].present?
  end

  def record_id
    params[:acceptance_id].presence || params[:contract_id].presence
  end
end
