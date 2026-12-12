# Edits the non-secret keys of one account's integration with an ERP (creating
# it when missing) for the MCP Auris admin tools (see EditsController). Secret
# keys are refused and never answered: changes show the masked `config`.
# Credentials are changed on the Super Admin screen.
class Api::V1::AurisAdmin::AccountIntegrationsController < Api::V1::AurisAdmin::EditsController
  before_action :set_integration

  def update
    config = params.require(:config).to_unsafe_h
    secrets = config.keys & @integration.erp_source.secret_keys
    return render_errors(["Secret keys can't be changed through the API: #{secrets.join(', ')}"]) if secrets.any?

    before = @integration.masked_config
    @integration.config_values = config
    return render_errors(@integration.errors.full_messages) unless @integration.valid?

    changes = changed_keys(before, @integration.masked_config)
    @integration.save! unless dry_run?
    render_changes("AccountIntegration erp_source=#{@integration.erp_source_id} of account=#{@integration.account_id}", changes)
  end

  private

  def set_integration
    account = Account.find(params[:account_id])
    @integration = account.account_integrations.find_or_initialize_by(erp_source: ErpSource.find(params[:erp_source_id]))
  end
end
