# Saving rewrites the n8n cache of the account's scenarios (SecretarySpecialScenario#refresh_cache).
class Api::V1::AurisAdmin::SecretarySpecialScenariosController < Api::V1::AurisAdmin::AccountRecordsController
  private

  def records
    @account.secretary_special_scenarios
  end

  def record_params
    params.require(:special_scenario).permit(:name, :situacao, :gatilho, :instrucao)
  end
end
