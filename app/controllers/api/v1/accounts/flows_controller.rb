class Api::V1::Accounts::FlowsController < Api::V1::Accounts::BaseController
  before_action :ensure_flow_builder
  before_action :fetch_flow, except: %i[index create import templates]
  before_action -> { authorize(@flow || Flow) }

  def index
    render json: { payload: Flows::Serializer.flows(Current.account.flows.kept.includes(:published_version, :created_by, :updated_by)
                                                          .order(updated_at: :desc).to_a) }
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
      @flow.update!(params.permit(:description, :folder_id))
    else
      # A blank flow starts with no gatilho: the editor opens empty, on "Adicionar primeiro passo".
      @flow = Current.account.flows.create!(name: params[:name], description: params[:description], folder_id: params[:folder_id],
                                            trigger: { 'type' => nil }, created_by: Current.user, updated_by: Current.user)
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

  # Only an archived flow is deleted: archiving first (it stops running) avoids deleting by mistake.
  def destroy
    return render json: { error: I18n.t('flows.errors.archive_first') }, status: :unprocessable_entity unless @flow.archived?

    @flow.update!(deleted_at: Time.current)
    head :ok
  end

  def archive
    stop_all(:flow_stopped)
    @flow.update!(archived_at: Time.current, status: @flow.live? ? :paused : @flow.status, updated_by: Current.user)
    render_flow
  end

  def unarchive
    @flow.update!(archived_at: nil, updated_by: Current.user)
    render_flow
  end

  def duplicate
    @flow = transfer.duplicate(@flow)
    render_flow
  end

  def import
    flow, unresolved = transfer.import(params.require(:flow).to_unsafe_h)
    flow.update!(folder_id: params[:folder_id]) if params[:folder_id].present?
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

  # "Executar agora" of a run without contact ("Uma execução só"): the current draft runs now, as a
  # test version like "Testar", without waiting for the schedule.
  def run_now
    return render_start_error(:not_single_run) unless Flows::RunMode.once?(@flow.trigger)

    result = Flows::PublishService.new(@flow, user: Current.user, test: true).perform
    return render json: { errors: result.errors, warnings: result.warnings }, status: :unprocessable_entity unless result.success?

    outcome = Flows::StartService.new(flow: @flow, started_by: :manual, version: result.version).perform
    return render_start_error(outcome.reason) unless outcome.started?

    render json: outcome.execution.as_json_payload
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

  # The AI assistant answers through ActionCable (`flow_assistant.reply`), matched by request_id.
  def assistant
    if Flows::AssistantService.api_key(Current.account).blank?
      return render json: { error: I18n.t('flows.errors.assistant_no_key') }, status: :unprocessable_entity
    end

    Flows::AssistantJob.perform_later(@flow, Current.user, params.require(:request_id).to_s, assistant_input)
    head :accepted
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
    permitted = params.permit(:name, :description, :status, :folder_id, tags: [])
    permitted[:tags] = [] if params.key?(:tags) && params[:tags].blank?
    permitted[:trigger] = params[:trigger].to_unsafe_h if params.key?(:trigger)
    permitted[:settings] = params[:settings].to_unsafe_h if params.key?(:settings)
    permitted
  end

  def assistant_input
    { 'messages' => Array(params[:messages]).map { |message| message.permit(:role, :content).to_h },
      'draft_graph' => params[:draft_graph]&.to_unsafe_h&.to_h, 'trigger' => params[:trigger]&.to_unsafe_h&.to_h }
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

  def after_status_change
    ensure_test_label if @flow.saved_change_to_status? && @flow.testing?
  end

  def stop_all(reason)
    @flow.executions.unfinished.to_a.count { |execution| Flows::FinishService.new(execution, reason).perform }
  end

  def ensure_test_label
    Current.account.labels.find_or_create_by!(title: Flow::TEST_LABEL)
  end
end
