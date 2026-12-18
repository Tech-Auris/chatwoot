# The only place that decides whether an AI teammate may use a tool (rule 7 of
# Auris Agents). A tool is used only when it is:
# - on the allowlist (the MCP Auris tools, all read-only, plus the write
#   actions that always wait for a person's approval);
# - off the fixed blocklist (`admin_*` and Super Admin tools), which nobody,
#   not even Super Admin, can turn on;
# - allowed to the person talking (a tool that shows what their access
#   profile hides needs the same capability).
# Every refusal goes to the audit trail.
class VirtualClinic::ToolPolicy
  class Refused < StandardError; end

  READ_TOOLS = %w[
    account_get agendamentos_resumo agents_list analytics_marketing atendimento_agora buscar_contato buscar_conversas
    campanhas_whatsapp conversao_por_campanha conversations_get_labels conversations_meta conversoes_pixel
    custom_attributes_list desempenho_atendentes falhas_envio fluxo_detalhe fluxo_execucoes fluxos_listar follow_ups
    follow_ups_em_andamento funil_etapa funil_resumo horarios_pico mensagens_agendadas perfis_de_acesso profile_get
    publicos reports_account_summary reports_v2_inboxes reports_v2_teams resumir_conversa resumo_periodo
    team_members_list teams_get teams_list templates_meta transferencias_ia_humano
  ].freeze
  BLOCKED = /admin/i
  # Tools that show what an access profile may hide.
  CAPABILITIES = { 'buscar_contato' => 'contacts.view_pii' }.freeze

  def self.write_tools
    VirtualClinic::WriteActions.keys
  end

  def self.allowlist
    READ_TOOLS + write_tools
  end

  def self.blocked?(name)
    name.to_s.match?(BLOCKED)
  end

  # On the allowlist and off the blocklist, whoever asks.
  def self.known?(name)
    !blocked?(name) && allowlist.include?(name.to_s)
  end

  # The tools a clinic skill may list, for the skill editor.
  def self.catalog
    allowlist.reject { |name| blocked?(name) }.map { |name| { key: name, write: write_tools.include?(name) } }
  end

  def initialize(account:, user:, agent_key: nil)
    @account = account
    @user = user
    @agent_key = agent_key
  end

  def allowed?(name)
    self.class.known?(name) && capability_allowed?(name)
  end

  # The tools of `names` this person may use.
  def permit(names)
    names.select { |name| allowed?(name) }
  end

  def check!(name)
    return if allowed?(name)

    refuse!(name, self.class.blocked?(name) ? 'blocked' : 'not_allowed')
  end

  def refuse!(name, reason, **details)
    VirtualClinic::Audit.log(account: @account, user: @user, agent_key: @agent_key, action: 'tool_refused',
                             details: { tool: name.to_s, reason: reason, **details }, refused: true)
    raise Refused, reason
  end

  private

  def capability_allowed?(name)
    capability = CAPABILITIES[name.to_s]
    return true if capability.nil?

    FeatureAccess.new(@account).allows?(@account.account_users.find_by(user: @user), capability)
  end
end
