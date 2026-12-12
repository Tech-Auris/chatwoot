class Api::V1::AurisAdmin::SecretaryConfirmationsController < Api::V1::AurisAdmin::AccountRecordsController
  private

  def records
    @account.secretary_confirmations
  end

  def record_params
    params.require(:confirmation).permit(:versao_workflow, :inbox_id, :calendar_id, :unidade_id, *SecretaryConfirmation::TEMPLATE_ATTRIBUTES)
  end

  # The checks of the Super Admin form: version, inbox of the account, template variables.
  def prepare(confirmation)
    confirmation.guided_form = true
  end
end
