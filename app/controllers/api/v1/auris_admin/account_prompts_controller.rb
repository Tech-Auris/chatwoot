class Api::V1::AurisAdmin::AccountPromptsController < Api::V1::AurisAdmin::AccountRecordsController
  private

  def records
    @account.account_prompts
  end

  def record_params
    params.require(:prompt).permit(:name, :ai_prompt_system_message, inbox_ids: [])
  end
end
