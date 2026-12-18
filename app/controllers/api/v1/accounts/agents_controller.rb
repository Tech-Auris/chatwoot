class Api::V1::Accounts::AgentsController < Api::V1::Accounts::BaseController
  before_action :fetch_agent, except: [:create, :index, :bulk_create]
  before_action :check_authorization
  before_action :ensure_assignable_role, only: [:create, :update]
  before_action :ensure_assignable_access_profile, only: [:create, :update]
  before_action :ensure_password_editable, only: [:update]
  before_action :validate_limit, only: [:create]
  before_action :validate_limit_for_bulk_create, only: [:bulk_create]

  MANAGER_ASSIGNABLE_ROLES = %w[agent manager].freeze

  def index
    @agents = agents
  end

  def create
    builder = AgentBuilder.new(
      email: new_agent_params['email'],
      name: new_agent_params['name'],
      role: new_agent_params['role'],
      availability: new_agent_params['availability'],
      auto_offline: new_agent_params['auto_offline'],
      password: new_agent_params['password'],
      inviter: current_user,
      account: Current.account
    )

    @agent = builder.perform
    assign_access_profile
    update_memberships
  end

  def update
    update_password if agent_params[:password].present?
    @agent.update!(agent_params.slice(:name).compact)
    @agent.current_account_user.update!(account_user_params)
    update_memberships
  end

  # The inboxes and teams the agent is in, for the edit form.
  def memberships
    service = memberships_service
    render json: { inbox_ids: service.inbox_ids, team_ids: service.team_ids }
  end

  def destroy
    @agent.current_account_user.destroy!
    delete_user_record(@agent)
    head :ok
  end

  def bulk_create
    emails = params[:emails]

    emails.each do |email|
      builder = AgentBuilder.new(
        email: email,
        name: email.split('@').first,
        inviter: current_user,
        account: Current.account
      )
      begin
        builder.perform
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.info "[Agent#bulk_create] ignoring email #{email}, errors: #{e.record.errors}"
      end
    end

    # This endpoint is used to bulk create agents during onboarding
    # onboarding_step key in present in Current account custom attributes, since this is a one time operation
    Current.account.custom_attributes.delete('onboarding_step')
    Current.account.save!
    head :ok
  end

  private

  def check_authorization
    authorize(@agent || User)
  end

  # A manager only hands out the agent and manager roles, to others or to herself. The professional
  # role only comes with the professional's Acesso tab (Professionals::LoginService), linked to the record.
  def ensure_assignable_role
    role = params.dig(:agent, :role)
    raise Pundit::NotAuthorizedError if role.to_s == 'professional' && !professional_agent?
    return if Current.account_user.administrator?

    raise Pundit::NotAuthorizedError if role.present? && MANAGER_ASSIGNABLE_ROLES.exclude?(role.to_s)
    raise Pundit::NotAuthorizedError if params[:custom_role_id].present?
  end

  def professional_agent?
    @agent.present? && @agent.current_account_user&.professional?
  end

  # An access profile goes only to an agent or manager of the profile's base role, never to the
  # member making the request (nobody changes their own access), an administrator or the AI user.
  # A default profile is never assigned: a member without a profile already follows it.
  def ensure_assignable_access_profile
    return unless params[:agent]&.key?(:access_profile_id)
    return render(json: { error: I18n.t('errors.access_profiles.own_profile') }, status: :forbidden) if @agent && @agent.id == current_user.id

    profile_id = params[:agent][:access_profile_id]
    return if profile_id.blank?

    profile = Current.account.access_profiles.find_by(id: profile_id)
    render_could_not_create_error(I18n.t('errors.access_profiles.not_assignable')) unless assignable_profile?(profile)
  end

  def assignable_profile?(profile)
    return false if profile.nil? || profile.default? || (@agent.present? && @agent.id == Conversation.ai_user_id)

    profile.base_role == target_role
  end

  # The role the member ends up with, which may change in the same request.
  def target_role
    (params.dig(:agent, :role).presence || @agent&.current_account_user&.role || 'agent').to_s
  end

  def assign_access_profile
    return unless params[:agent]&.key?(:access_profile_id)

    @agent.account_users.find_by(account_id: Current.account.id).update!(access_profile_id: params[:agent][:access_profile_id].presence)
  end

  # Someone who is also in another account keeps their password: it is not this account's to change.
  def ensure_password_editable
    return if params.dig(:agent, :password).blank? || @agent.account_users.one?

    render_could_not_create_error(I18n.t('errors.agents.password_not_editable'))
  end

  # Set from the dashboard, so the agent can sign in without the confirmation email.
  def update_password
    @agent.skip_confirmation! unless @agent.confirmed?
    @agent.update!(agent_params.slice(:password, :password_confirmation))
    ActivityLog.record!(
      auditable: @agent, account_id: Current.account.id, action: 'update', label: @agent.name,
      changes: { 'password' => [ActivityLog::FILTERED, ActivityLog::FILTERED] }
    )
  end

  def memberships_service
    Agents::MembershipsService.new(account: Current.account, user: @agent)
  end

  # Only the lists the form sent: an API call without them keeps the agent's
  # inboxes and teams as they are.
  def update_memberships
    lists = params.slice(:inbox_ids, :team_ids).permit(inbox_ids: [], team_ids: [])
    return if lists.empty?

    memberships_service.assign(inbox_ids: lists[:inbox_ids], team_ids: lists[:team_ids])
  end

  # access_profile_id may be sent empty to bring the member back to the role default.
  def account_user_params
    attributes = agent_params.slice(*account_user_attributes).to_h.compact
    attributes['access_profile_id'] = params[:agent][:access_profile_id].presence if params[:agent].key?(:access_profile_id)
    attributes
  end

  def fetch_agent
    @agent = agents.find(params[:id])
  end

  def account_user_attributes
    [:role, :availability, :auto_offline, :access_profile_id, :title]
  end

  def allowed_agent_params
    [:name, :email, :role, :availability, :auto_offline, :password, :password_confirmation, :access_profile_id, :title]
  end

  def agent_params
    params.require(:agent).permit(allowed_agent_params)
  end

  def new_agent_params
    params.require(:agent).permit(:email, :name, :role, :availability, :auto_offline, :password)
  end

  def agents
    @agents ||= Current.account.users.order_by_full_name.includes({ account_users: :access_profile }, { avatar_attachment: [:blob] })
  end

  def validate_limit_for_bulk_create
    limit_available = params[:emails].count <= available_agent_count

    render_payment_required('Account limit exceeded. Please purchase more licenses') unless limit_available
  end

  def validate_limit
    render_payment_required('Account limit exceeded. Please purchase more licenses') unless can_add_agent?
  end

  def available_agent_count
    Current.account.usage_limits[:agents] - agents.count
  end

  def can_add_agent?
    available_agent_count.positive?
  end

  def delete_user_record(agent)
    DeleteObjectJob.perform_later(agent) if agent.reload.account_users.blank?
  end
end

Api::V1::Accounts::AgentsController.prepend_mod_with('Api::V1::Accounts::AgentsController')
