# The AI teammates of Auris Agents in an internal chat channel (T16). Members
# of the channel see them; administrators of the account or of the channel add
# and remove them, never in a direct message. Adding one is Padrão (403
# `plan_required` on Free). Accounts without Auris Agents get a 404.
class Api::V1::Accounts::InternalChat::ChannelAgentsController < Api::V1::Accounts::InternalChat::BaseController
  include Events::Types
  include VirtualClinicPlanGate

  before_action :ensure_auris_agents!
  before_action :current_channel
  before_action -> { require_plan!('channel_agents') }, only: :create

  def index
    authorize current_channel, :show?, policy_class: InternalChat::ChannelPolicy
    render json: current_channel.channel_agents.includes(:agent).map { |channel_agent| channel_agent.agent.chat_sender_data }
  end

  def create
    authorize current_channel, :update?, policy_class: InternalChat::ChannelPolicy
    agent = find_agent(params[:agent_key])
    return render json: { error: 'agent_disabled' }, status: :unprocessable_entity unless enabled?(agent)

    current_channel.channel_agents.find_or_create_by!(agent: agent) { |channel_agent| channel_agent.added_by = Current.user }
    dispatch_channel_update
    render json: agent.chat_sender_data, status: :created
  end

  def destroy
    authorize current_channel, :update?, policy_class: InternalChat::ChannelPolicy
    current_channel.channel_agents.find_by!(agent: find_agent(params[:id])).destroy!
    dispatch_channel_update
    head :ok
  end

  private

  def ensure_auris_agents!
    head :not_found unless Current.account.virtual_clinic_enabled?
  end

  # Clara, Helena and Luciano get their rows on first use (VirtualClinic::AgentProvisioner).
  def find_agent(key)
    agents = Current.account.virtual_clinic_agents
    agents.find_by(key: key.to_s) || (VirtualClinic::AgentProvisioner.ensure!(Current.account) && agents.find_by!(key: key.to_s))
  end

  def enabled?(agent)
    VirtualClinic::Persona.find!(agent.key, account: Current.account).enabled?
  end

  def dispatch_channel_update
    Rails.configuration.dispatcher.dispatch(INTERNAL_CHAT_CHANNEL_UPDATED, Time.zone.now, channel: current_channel)
  end
end
