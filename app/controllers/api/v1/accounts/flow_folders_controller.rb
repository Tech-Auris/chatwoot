# Folders of the Fluxos screen. Deleting a folder keeps what it holds: its flows
# and subfolders move up to its parent.
class Api::V1::Accounts::FlowFoldersController < Api::V1::Accounts::BaseController
  before_action :ensure_flow_builder
  before_action :fetch_folder, only: %i[update destroy]
  before_action -> { authorize(@folder || FlowFolder) }

  def index
    render json: { payload: Current.account.flow_folders.order(:name).map(&:as_json_payload) }
  end

  def create
    folder = Current.account.flow_folders.create!(params.permit(:name, :parent_id))
    render json: folder.as_json_payload
  end

  def update
    @folder.update!(params.permit(:name))
    render json: @folder.as_json_payload
  end

  def destroy
    @folder.destroy_into_parent!
    head :ok
  end

  private

  def ensure_flow_builder
    render json: { error: 'Flow builder is not enabled for this account.' }, status: :forbidden unless Current.account.feature_flow_builder?
  end

  def fetch_folder
    @folder = Current.account.flow_folders.find(params[:id])
  end
end
