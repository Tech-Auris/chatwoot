# What the Clínica virtual page needs to know before drawing the AI team:
# which teammates this user sees, and whether (or why not) they can talk to each.
class Api::V2::Accounts::VirtualClinic::ConfigsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'
  def show
    authorize :virtual_clinic, :show?
    render json: {
      ai_team: {
        visible: clinic_policy.ai_team_visible?,
        chat_enabled: members.any? { |member| member[:chat_enabled] },
        chat_missing: chat_missing,
        members: members,
        manages_team: clinic_policy.ai_team_manager?,
        daily_question_limit: ::VirtualClinic::QuestionLimit.for(Current.account),
        can_manage_settings: clinic_policy.update_settings?,
        can_edit_layout: clinic_policy.update_layout?,
        roster: roster,
        seasons: seasons,
        timezone: time_zone.tzinfo.name,
        **plan
      },
      assets_version: ::VirtualClinic::AssetStore.version
    }
  end

  private

  # Free or Padrão, and which features show a padlock.
  def plan
    { plan: ::VirtualClinic::Plan.name(Current.account), locks: ::VirtualClinic::Plan.locks(Current.account) }
  end

  def clinic_policy
    @clinic_policy ||= VirtualClinicPolicy.new(pundit_user, :virtual_clinic)
  end

  # Why the teammates this member may talk to are off (no MCP, no OpenAI key).
  def chat_missing
    clinic_policy.missing_requirement if members.any? { |member| member[:chat_access] }
  end

  # The teammates this member sees, each with whether their access profile lets them talk to it
  # (`chat_access`) and whether they can right now (`chat_enabled`: also needs the MCP and the key).
  # Also the last message and the unread answers of the user's conversation with each (the Equipe list).
  def members
    @members ||= ::VirtualClinic::Persona.all(account: Current.account).filter_map do |persona|
      next unless clinic_policy.sees?(persona.key)

      access = clinic_policy.access?(persona.key)
      persona.as_json.merge(chat_access: access, chat_enabled: access && clinic_policy.missing_requirement.nil?,
                            **team_inbox.fetch(persona.key, { last_message: nil, unread_count: 0 }))
    end
  end

  def team_inbox
    @team_inbox ||= ::VirtualClinic::TeamInbox.for(account: Current.account, user: Current.user)
  end

  # Clara, Helena and Luciano, on or off, for those who turn them on and off (the "Equipe de IA" dialog).
  # The clinic's own agents are turned on and off in Auris Agents.
  def roster
    return [] unless clinic_policy.update_layout?

    ::VirtualClinic::Persona.all(account: Current.account).reject(&:clinic?).map do |persona|
      { persona: persona.key, name: persona.name, enabled: persona.enabled?, can_disable: persona.can_disable? }
    end
  end

  # The clinic's time zone (the reporting one), as the browser names it:
  # the account may store a Rails name such as "Brasilia".
  def time_zone
    @time_zone ||= ActiveSupport::TimeZone[Current.account.reporting_timezone.presence || 'America/Sao_Paulo']
  end

  # The decoration packs in season now, and every seasonal folder/accessory
  # (hidden out of season).
  def seasons
    today = Time.current.in_time_zone(time_zone).to_date
    active = ::VirtualClinic::Season.active(today).map do |season|
      season.slice(:key, :folder, :accessory).merge(until: season[:to] && Date.new(today.year, *season[:to]).strftime('%d/%m'))
    end
    { active: active,
      folders: ::VirtualClinic::Season.folders, accessories: ::VirtualClinic::Season.accessories }
  end
end
