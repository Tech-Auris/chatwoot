class SuperAdmin::SecretaryConfirmationsController < SuperAdmin::ApplicationController
  def scoped_resource
    resource_class.includes(:account).order(:account_id, :id)
  end

  # A new row starts on the current n8n flow version.
  def new_resource(attributes = { versao_workflow: SecretaryConfirmation::WORKFLOW_VERSIONS.keys.first })
    super.tap { |confirmation| confirmation.guided_form = true }
  end

  def find_resource(param)
    super.tap { |confirmation| confirmation.guided_form = true }
  end
end
