# Opens the signed link handed out by ContractingRecordsController#proof_link
# and #contract_link, in the browser, with no token header. The link names who
# asked for it; that person must still be a super admin, and the download is
# logged apart from the link.
class Api::V1::AurisAdmin::ContractingRecordDownloadsController < ApplicationController
  before_action :read_link

  def show
    user = User.find_by(id: @link['user_id'])
    return head :forbidden unless user.is_a?(::SuperAdmin)

    CommercialRecordAccess.create!(user_id: user.id, role: user.super_admin_role, action: "#{@link['kind']}_download",
                                   record_type: @link['kind'], record_id: @link['record_id'], ip_address: request.remote_ip)
    response.headers['Cache-Control'] = 'no-store'
    file, filename = generate
    send_data file, type: 'application/pdf', filename: filename, disposition: 'attachment'
  rescue Sales::Records::AcceptanceProofService::OverloadError => e
    render plain: e.message, status: :too_many_requests
  rescue Sales::Records::AcceptanceProofService::NotSigned, Sales::Records::AcceptanceProofService::HashMismatch,
         Sales::Records::ContractFileService::Unavailable => e
    render plain: e.message, status: :unprocessable_entity
  end

  private

  def read_link
    @link = Sales::Records::DownloadLink.read(params[:token])
    head :gone if @link.nil?
  end

  def generate
    if @link['kind'] == 'contract_pdf'
      service = Sales::Records::ContractFileService.new(SalesContract.find(@link['record_id']))
      [service.perform, service.filename]
    else
      service = Sales::Records::AcceptanceProofService.new(TermsAcceptance.find(@link['record_id']))
      [service.to_pdf, service.filename]
    end
  end
end
