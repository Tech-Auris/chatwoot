# The AI agents of the clinic. Administrators and managers see Clara, Helena
# and Luciano (set up by Auris) and, on the Padrão plan, create agents from a
# template (Financeiro, Pós-consulta, Recepção…) with a name, look, desk on the
# map, role, skills and the roles that may talk to them. Clinic agents only
# talk to the team, never to patients. Every change goes to the audit trail.
class Api::V2::Accounts::VirtualClinic::AgentsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'
  TEMPLATES = YAML.load_file(Rails.root.join('config/virtual_clinic/agent_templates.yml')).freeze
  ROLES = %w[manager agent].freeze

  before_action { authorize :virtual_clinic, :ai_team_manager? }
  before_action(except: :index) { require_plan!('clinic_agents') }
  before_action { ::VirtualClinic::AgentProvisioner.ensure!(Current.account) }
  before_action :set_agent, only: %i[update destroy]

  def index
    render json: { agents: Current.account.virtual_clinic_agents.includes(:skills).order(:id).map(&:as_json),
                   templates: TEMPLATES.map { |key, template| template.merge('key' => key) },
                   skills: skills, roles: ROLES }
  end

  def create
    agent = Current.account.virtual_clinic_agents.new(origin: :clinic, key: new_key)
    save(agent, 'agent_created')
  end

  def update
    save(@agent, 'agent_updated')
  end

  def destroy
    @agent.destroy!
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'agent_deleted', details: { key: @agent.key, name: @agent.name })
    head :ok
  end

  private

  def skills
    VirtualClinicSkill.available_to(Current.account).order(:origin, :name).map { |skill| skill.slice(:id, :key, :name, :origin) }
  end

  def set_agent
    @agent = Current.account.virtual_clinic_agents.clinic.find_by!(key: params[:id])
  end

  def save(agent, action)
    agent.assign_attributes(agent_params)
    if agent.save
      link_skills(agent) if params.key?(:skill_ids)
      ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: action, subject: agent,
                                 details: agent_params.to_h.except('avatar', 'desk'))
      render json: agent.reload.as_json
    else
      refuse(agent)
    end
  end

  def refuse(agent)
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'agent_refused', refused: true,
                               details: { errors: agent.errors.full_messages })
    render json: { message: agent.errors.full_messages.join(' '), errors: agent.errors.full_messages }, status: :unprocessable_entity
  end

  def agent_params
    permitted = params.permit(:name, :title, :role, :scope, :instructions, :template, :enabled, who_can_talk: [], avatar: [:sheet], desk: [:slot])
    permitted[:who_can_talk] &= ROLES if permitted.key?(:who_can_talk)
    permitted
  end

  def link_skills(agent)
    skills = VirtualClinicSkill.available_to(Current.account).where(id: Array(params[:skill_ids]))
    agent.agent_skills.where.not(skill_id: skills.select(:id)).destroy_all
    skills.each { |skill| agent.agent_skills.find_or_create_by!(skill: skill) }
  end

  def new_key
    base = I18n.transliterate(params[:name].to_s).downcase.gsub(/[^a-z0-9]+/, '_').gsub(/\A_+|_+\z/, '').first(24).presence || 'agente'
    base = "agente_#{base}" unless base.match?(/\A[a-z]/)
    "#{base}_#{SecureRandom.alphanumeric(4).downcase}"
  end
end
