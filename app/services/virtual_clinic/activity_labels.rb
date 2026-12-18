# The text of each step of "what the agents are doing" (T01c): a fixed table
# from tool to i18n key. Only the key (and, for a hand-off, the teammate's
# name) reaches the screen: never the arguments of the tool or the request,
# so no patient data goes there.
module VirtualClinic::ActivityLabels
  PREFIX = 'AURIS_AGENTS.ACTIVITY.'.freeze
  UNDERSTANDING = "#{PREFIX}UNDERSTANDING".freeze
  WORKING = "#{PREFIX}WORKING".freeze
  ASKING = "#{PREFIX}ASKING".freeze
  WAITING_APPROVAL = "#{PREFIX}WAITING_APPROVAL".freeze

  GROUPS = {
    'CHECKING_SCHEDULE' => %w[agendamentos_resumo horarios_pico],
    'CHECKING_CONVERSATIONS' => %w[atendimento_agora buscar_conversas resumir_conversa conversations_meta
                                   conversations_get_labels transferencias_ia_humano],
    'CHECKING_CONTACTS' => %w[buscar_contato custom_attributes_list publicos],
    'CHECKING_FOLLOW_UPS' => %w[follow_ups follow_ups_em_andamento mensagens_agendadas],
    'CHECKING_FUNNEL' => %w[funil_etapa funil_resumo],
    'CHECKING_REPORTS' => %w[reports_account_summary reports_v2_inboxes reports_v2_teams resumo_periodo desempenho_atendentes],
    'CHECKING_MARKETING' => %w[analytics_marketing campanhas_whatsapp conversao_por_campanha conversoes_pixel templates_meta
                               falhas_envio],
    'CHECKING_TEAM' => %w[agents_list team_members_list teams_get teams_list perfis_de_acesso profile_get account_get],
    'CHECKING_FLOWS' => %w[fluxo_detalhe fluxo_execucoes fluxos_listar],
    'REMEMBERING' => %w[lembrar esquecer],
    'SEARCHING_HISTORY' => %w[buscar_historico],
    'PREPARING_ROUTINE' => %w[criar_rotina tarefa_em_segundo_plano sem_novidade],
    'DRAWING_CHART' => %w[render_chart]
  }.freeze
  BY_TOOL = GROUPS.flat_map { |label, tools| tools.map { |tool| [tool, "#{PREFIX}#{label}"] } }.to_h.freeze

  module_function

  def for_tool(name)
    return WAITING_APPROVAL if VirtualClinic::ToolPolicy.write_tools.include?(name.to_s)
    return ASKING if name.to_s.start_with?('perguntar_')

    BY_TOOL.fetch(name.to_s, WORKING)
  end
end
