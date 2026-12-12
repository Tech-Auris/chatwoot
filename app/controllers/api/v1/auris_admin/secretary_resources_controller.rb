class Api::V1::AurisAdmin::SecretaryResourcesController < Api::V1::AurisAdmin::AccountRecordsController
  private

  def records
    @account.secretary_resources
  end

  def record_params
    params.require(:resource).permit(:key, :idioma, :caption, :resource_url, :secretary_resource_type_id)
  end
end
