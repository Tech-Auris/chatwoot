class Api::V1::Accounts::FlowsController < Api::V1::Accounts::BaseController
  before_action :ensure_flow_builder
  before_action :fetch_flow, except: %i[index create import templates]
  before_action -> { authorize(@flow || Flow) }

  def index
    render json: { payload: Flows::Serializer.flows(Current.account.flows.kept.includes(:published_version, :created_by, :updated_by)
                                                          .order(Arel.sql('system_key IS NULL'), updated_at: :desc).to_a) }
  end

  def templates
    render json: { payload: Flows::TransferService.templates }
  end

  def show
    render_flow
  end

  def create
    template = Flows::TransferService.template(params[:template]) if params[:template].present?
    if template
      @flow, = transfer.import(template, name: params[:name])
      @flow.update!(description: params[:description]) if params.key?(:description)
    else
      @flow = Current.account.flows.create!(name: params[:name], description: params[:description], created_by: Current.user,
                                            updated_by: Current.user)
    end
    render_flow
  end

  def update
    return render_conflict if stale_draft?

    @flow.assign_attributes(flow_params)
    @flow.draft_graph = Flows::SecretHeaders.absorb!(@flow, params[:draft_graph].to_unsafe_h) if params.key?(:draft_graph)
    @flow.updated_by = Current.user
    return render json: { error: @flow.errors.full_messages.to_sentence }, status: :unprocessable_entity unless @flow.save

    after_status_change
    render_flow
  end

  def destroy
    stop_all(:flow_stopped)
    @flow.update!(deleted_at: Time.current, status: :paused)
    head :ok
  end

  def duplicate
    @flow = transfer.duplicate(@flow)
    render_flow
  end

  def import
    flow, unresolved = transfer.import(params.require(:flow).to_unsafe_h)
    render json: { flow: Flows::Serializer.flow(flow, full: true), unresolved: unresolved }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def export
    render json: transfer.export(@flow)
  end

  def validate
    graph = params.key?(:draft_graph) ? params[:draft_graph].to_unsafe_h : @flow.draft_graph
    validator = Flows::GraphValidator.new(@flow, graph)
    render json: { errors: validator.errors, warnings: validator.warnings }
  end

  def publish
    result = Flows::PublishService.new(@flow, user: Current.user).perform
    return render json: { errors: result.errors, warnings: result.warnings }, status: :unprocessable_entity unless result.success?

    render json: { flow: Flows::Serializer.flow(@flow.reload, full: true), version: Flows::Serializer.version(result.version) }
  end

  def test
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    ensure_test_label
    result = Flows::PublishService.new(@flow, user: Current.user, test: true).perform
    return render json: { errors: result.errors, warnings: result.warnings }, status: :unprocessable_entity unless result.success?

    outcome = Flows::StartService.new(flow: @flow, conversation: conversation, started_by: :test, version: result.version).perform
    unless outcome.started?
      return render json: { error: I18n.t("flows.start_errors.#{outcome.reason}"), reason: outcome.reason },
                    status: :unprocessable_entity
    end

    render json: outcome.execution.as_json_payload
  end

  def stop_executions
    render json: { stopped: stop_all(:flow_stopped) }
  end

  def attachments
    blob = ActiveStorage::Blob.create_and_upload!(io: params[:attachment], filename: params[:attachment].original_filename,
                                                  content_type: params[:attachment].content_type)
    @flow.files.attach(blob)
    render json: { blob_id: blob.id, filename: blob.filename.to_s, file_type: blob.content_type,
                   file_url: Rails.application.routes.url_helpers.rails_blob_url(blob, only_path: true) }
  end

  private

  def render_start_error(reason)
    render json: { error: I18n.t("flows.start_errors.#{reason}"), reason: reason }, status: :unprocessable_entity
  end

  def ensure_flow_builder
    render json: { error: 'Flow builder is not enabled for this account.' }, status: :forbidden unless Current.account.feature_flow_builder?
  end

  def fetch_flow
    @flow = Current.account.flows.kept.find(params[:id])
  end

  def transfer
    Flows::TransferService.new(Current.account, user: Current.user)
  end

  def flow_params
    permitted = params.permit(:name, :description, :status)
    permitted[:trigger] = params[:trigger].to_unsafe_h if params.key?(:trigger)
    permitted[:settings] = params[:settings].to_unsafe_h if params.key?(:settings)
    permitted
  end

  def stale_draft?
    params.key?(:draft_graph) && params.key?(:lock_version) && params[:lock_version].to_i != @flow.lock_version
  end

  def render_conflict
    render json: { error: I18n.t('flows.errors.stale'), updated_by: Flows::Serializer.user(@flow.updated_by) }, status: :conflict
  end

  def render_flow
    render json: Flows::Serializer.flow(@flow.reload, full: true)
  end

  # Pausing the default flow is the safety valve: the conversations parked on the Secretária end too
  # (without touching the AI), so the account is back to having no flow at all.
  def after_status_change
    return unless @flow.saved_change_to_status?

    ensure_test_label if @flow.testing?
    return unless @flow.paused? && @flow.system?

    @flow.executions.unfinished.where(waiting_for: 'secretary').find_each do |execution|
      Flows::FinishService.new(execution, :flow_stopped).perform
    end
  end

  def stop_all(reason)
    @flow.executions.unfinished.to_a.count { |execution| Flows::FinishService.new(execution, reason).perform }
  end

  def ensure_test_label
    Current.account.labels.find_or_create_by!(title: Flow::TEST_LABEL)
  end
end
