# Answers "may this member use feature X?" for one account. Every role-based access decision a
# gated feature makes goes through here, so a downstream build can refine it by prepending a
# `<Extension>::FeatureAccess` module (see `prepend_mod_with` below) without touching the callers.
#
# Administrators and the AI user may use everything, and someone without a membership in the
# account gets nothing. Everyone else gets the default of their role (`agent_default` or
# `manager_default`), unless their access profile (AccessProfile) turns the capability on or off.
#
# Each capability declares:
# - group: the block it is shown in by the access profile editor;
# - agent_default / manager_default: the answer for a member without a profile. A lambda receives
#   the account, for defaults an account setting decides (Super Admin or account toggles);
# - grantable_to: the base roles a profile may turn it on for (the ceiling). Whatever an Agent
#   profile may get, a Manager profile may get too. Administrator-only operations are not
#   capabilities at all, so no profile ever reaches them;
# - requires: capabilities that must also be allowed for this one to be;
# - available: optional lambda on the account; when false (a menu the account did not contract),
#   the editor does not offer the capability.
class FeatureAccess
  BASE_ROLES = %w[agent manager].freeze
  GROUPS = %i[modules tickets conversations patient_data contacts ai_team].freeze

  BOTH = %i[agent manager].freeze

  CAPABILITIES = {
    # Menus visíveis
    'module.home' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'internal_chat.access' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'module.tickets' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'module.patients' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'module.erp_agenda' => {
      group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH,
      available: ->(account) { account.management_menu_enabled }
    },
    'module.financial' => {
      group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH,
      available: ->(account) { account.erp_enabled }
    },
    'module.virtual_clinic' => {
      group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH,
      available: ->(account) { account.virtual_clinic_enabled }
    },
    'module.funnel' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'module.contacts' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },
    'module.marketing' => { group: :modules, agent_default: true, manager_default: true, grantable_to: BOTH },

    # Tickets: approving (or rejecting) a ticket of the team before it goes to Auris, when the
    # account turned `ticket_approval_required` on.
    'tickets.approve' => {
      group: :tickets, agent_default: false, manager_default: true, grantable_to: BOTH, requires: %w[module.tickets]
    },

    # Conversas
    'conversations.view_unassigned' => {
      group: :conversations, manager_default: true, grantable_to: BOTH,
      agent_default: ->(account) { !account.hide_agent_unassigned_tab }
    },
    'conversations.view_others' => {
      group: :conversations, manager_default: true, grantable_to: BOTH,
      agent_default: ->(account) { !account.hide_agent_all_tab }
    },
    'conversations.view_ai' => { group: :conversations, agent_default: true, manager_default: true, grantable_to: BOTH },
    'conversations.all_inboxes' => { group: :conversations, agent_default: false, manager_default: true, grantable_to: %i[manager] },
    'conversations.create' => { group: :conversations, agent_default: true, manager_default: true, grantable_to: BOTH },
    'messages.delete' => {
      group: :conversations, manager_default: true, grantable_to: BOTH,
      agent_default: ->(account) { !account.disable_agent_message_deletion }
    },

    # Dados do paciente
    'contacts.view_pii' => { group: :patient_data, agent_default: true, manager_default: true, grantable_to: BOTH },

    # Contatos
    'contacts.export' => {
      group: :contacts, agent_default: false, manager_default: true, grantable_to: BOTH, requires: %w[contacts.view_pii]
    },
    'contacts.import' => { group: :contacts, agent_default: false, manager_default: true, grantable_to: BOTH },
    'contacts.delete' => { group: :contacts, agent_default: false, manager_default: true, grantable_to: BOTH },

    # Equipe de IA (Clínica virtual): talking to each AI teammate. Without it, the teammate is hidden,
    # except Clara, who stays on the map for everyone (see VirtualClinicPolicy#sees?).
    **%w[secretary manager marketing].to_h do |persona|
      ["ai_team.#{persona}", {
        group: :ai_team, agent_default: false, manager_default: true, grantable_to: BOTH,
        requires: %w[module.virtual_clinic], available: ->(account) { account.virtual_clinic_enabled }
      }]
    end
  }.freeze

  attr_reader :account

  def initialize(account)
    @account = account
  end

  def capabilities
    CAPABILITIES
  end

  def allows?(account_user, capability)
    config = capabilities.fetch(capability)
    return false if account_user.nil? || account_user.account_id != account.id
    return true if unrestricted?(account_user)

    agent_allows?(account_user, capability, config) &&
      Array(config[:requires]).all? { |required| allows?(account_user, required) }
  end

  # The account's users holding the capability, as a relation, for audiences and candidate lists.
  def users_with(capability)
    capabilities.fetch(capability)
    account_users = account.account_users.includes(:access_profile)
    account.users.where(id: account_users.select { |account_user| allows?(account_user, capability) }.map(&:user_id))
  end

  def granted(account_user)
    capabilities.keys.select { |capability| allows?(account_user, capability) }
  end

  # Whether a profile with this base role may turn the capability on (the role ceiling).
  def grantable?(base_role, capability)
    config = capabilities[capability]
    config.present? && config[:grantable_to].include?(base_role.to_sym)
  end

  def default_for(base_role, capability)
    value = capabilities.fetch(capability)[:"#{base_role}_default"]
    value.respond_to?(:call) ? value.call(account).present? : value
  end

  # What the access profile editor draws: the capabilities this account offers, by group, with each
  # base role's default and ceiling.
  def catalog
    capabilities.filter_map do |key, config|
      next if config[:available] && !config[:available].call(account)

      {
        key: key,
        group: config[:group],
        requires: Array(config[:requires]),
        defaults: BASE_ROLES.index_with { |role| default_for(role, key) },
        grantable_to: config[:grantable_to].map(&:to_s)
      }
    end
  end

  private

  def default_profile(role)
    @default_profiles ||= account.access_profiles.defaults.index_by(&:base_role)
    @default_profiles[role]
  end

  def unrestricted?(account_user)
    account_user.administrator? || account_user.user_id == Conversation.ai_user_id
  end

  # The member's own answer, before `requires`: the choice of their profile (or, without one, of
  # their role's default profile) when it has one for this capability and the capability is within
  # the role ceiling, else the role default.
  def agent_allows?(account_user, capability, _config)
    role = account_user.role
    default = default_for(role, capability)
    profile = account_user.access_profile || default_profile(role)
    return default unless profile && profile.base_role == role && grantable?(role, capability)

    profile.permissions.fetch(capability, default)
  end
end

FeatureAccess.prepend_mod_with('FeatureAccess')
