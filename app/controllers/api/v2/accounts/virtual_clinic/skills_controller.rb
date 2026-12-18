# The skills of the AI team. Administrators and managers see the Auris
# skills (read-only) and, on the Padrão plan, create, edit and delete the
# clinic's own and pick which agents use them. Every save is checked by
# VirtualClinic::SkillValidator and goes to the audit trail, refused or not.
class Api::V2::Accounts::VirtualClinic::SkillsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'

  before_action { authorize :virtual_clinic, :ai_team_manager? }
  before_action(except: :index) { require_plan!('clinic_skills') }
  before_action { ::VirtualClinic::AgentProvisioner.ensure!(Current.account) }
  before_action :set_skill, only: %i[update destroy]

  def index
    skills = VirtualClinicSkill.available_to(Current.account).includes(:agents).order(:origin, :name)
    render json: { skills: skills.map { |skill| payload(skill) }, tools: ::VirtualClinic::ToolPolicy.catalog,
                   agents: Current.account.virtual_clinic_agents.order(:id).map { |agent| agent.slice(:key, :name, :origin) } }
  end

  def create
    save(Current.account.virtual_clinic_skills.new(origin: :clinic, key: "skill_#{SecureRandom.hex(4)}", created_by: Current.user),
         'skill_created')
  end

  def update
    save(@skill, 'skill_updated')
  end

  def destroy
    @skill.destroy!
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: 'skill_deleted', subject: @skill,
                               details: { name: @skill.name, version: @skill.version })
    head :ok
  end

  private

  def set_skill
    @skill = Current.account.virtual_clinic_skills.clinic.find(params[:id])
  end

  def save(skill, action)
    skill.assign_attributes(skill_params.merge(updated_by: Current.user))
    if skill.save
      link_agents(skill) if params.key?(:agent_keys)
      audit(skill, action)
      render json: payload(skill.reload)
    else
      audit(skill, 'skill_refused', refused: true)
      render json: { message: skill.errors.full_messages.join(' '), errors: skill.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def skill_params
    params.permit(:name, :instructions, tool_keys: [])
  end

  def link_agents(skill)
    agents = Current.account.virtual_clinic_agents.where(key: Array(params[:agent_keys]))
    skill.agent_skills.where.not(agent_id: agents.select(:id)).destroy_all
    agents.each { |agent| skill.agent_skills.find_or_create_by!(agent: agent) }
  end

  def audit(skill, action, refused: false)
    details = { name: skill.name, version: skill.version, tool_keys: skill.tool_keys, instructions: skill.instructions }
    details[:errors] = skill.errors.full_messages if refused
    ::VirtualClinic::Audit.log(account: Current.account, user: Current.user, action: action, subject: skill.persisted? ? skill : nil,
                               details: details, refused: refused)
  end

  # Only this account's agents, for an Auris skill shared by every clinic.
  def payload(skill)
    skill.as_json.merge(agent_keys: skill.agents.select { |agent| agent.account_id == Current.account.id }.map(&:key))
  end
end
