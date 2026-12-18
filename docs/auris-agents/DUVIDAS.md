# Auris Agents V3: dúvidas e escolhas

Cada item registra a tarefa, a dúvida e a escolha feita (a opção mais segura e simples).

## T00 · Renomear para "Auris Agents"
- **Dúvida:** o título da aba do navegador deveria mudar para "Auris Agents".
  **Escolha:** o dashboard não define título por página (a aba mostra o nome da instalação), então não havia texto a trocar. Também foram renomeados os rótulos do Super Admin dos modelos de IA (`installation_config.yml`).

## T01 · Agentes no banco (17th71zeh08)
- **Dúvida:** o nome do agente agora existe em dois lugares (`virtual_clinic_agents.name` e o nome dado no editor do mapa, em `layout.team`).
  **Escolha:** o nome do editor continua valendo primeiro, para não mudar o editor; a linha do banco vale quando o editor não tem nome (sempre o caso dos agentes da clínica).
- **Dúvida:** contas que ganharem o Auris Agents depois da migração.
  **Escolha:** sem linha no banco, a `Persona` usa o YAML (igual a hoje); as linhas são criadas sob demanda por `VirtualClinic::AgentProvisioner.ensure!` (idempotente) quando a conta abre a lista de agentes ou de skills.
