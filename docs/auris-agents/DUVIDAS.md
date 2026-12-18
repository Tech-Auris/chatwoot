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

## T02 · Skills e segurança da regra 7 (17th71zeh07)
- **Dúvida:** qual flag define o plano Padrão. A especificação dizia `erp_enabled`, mas o ERP é outro módulo.
  **Decisão do Fábio (18/12):** `VirtualClinic::Plan.standard?` usa `virtual_clinic_enabled`, então toda conta com a Clínica Virtual tem tudo liberado por enquanto. O Free com cadeado continua no código e nos specs (simulado), para quando os planos forem separados.
- **Dúvida:** onde registrar o "Contratar" do cadeado. O Prontuário tem um `PlanUpgradeEvent` próprio, também fora da `develop`.
  **Escolha:** registrar na trilha de auditoria do Auris Agents (`virtual_clinic_audit_logs`, ação `upgrade_interest`). Depois que o #1122 entrar, vale unificar com `plan_upgrade_events`.
- **Dúvida:** o que é "a interseção entre as ferramentas da skill e o perfil de quem fala".
  **Escolha:** o MCP já roda com o token da própria pessoa (vê só o que ela vê). No servidor, uma ferramenta que mostra o que o perfil pode esconder exige a mesma capacidade: hoje `buscar_contato` exige `contacts.view_pii`. O mapa fica em `VirtualClinic::ToolPolicy::CAPABILITIES`.
- **Dúvida:** a allowlist de ferramentas.
  **Escolha:** lista fixa no servidor com as ferramentas de leitura do MCP da Auris (todas menos `admin_*`) mais as ações de escrita da T10. A blocklist recusa qualquer nome com `admin`, e nem o Super Admin libera.
- **Precisa existir no MCP (fora deste repositório):** token só de leitura, limitado à conta e ao perfil. O servidor daqui já força o `account_id` da sessão em toda chamada e recusa outro.
- **Dúvida:** o filtro de conteúdo (URL, código, chave, "ignore as regras", CPF, telefone, e-mail) pode recusar textos legítimos (por exemplo, a palavra "senha").
  **Escolha:** preferir recusar (mais seguro). A mensagem diz o motivo, para a pessoa reescrever.

## T03 · Agentes criados pela clínica (17th71zeh08)
- **Dúvida:** a conversa (`virtual_clinic_threads.persona`) era um enum fixo de Clara, Helena e Luciano.
  **Escolha:** `persona` passou a aceitar nulo e a conversa ganhou `agent_id` (agente da clínica). As conversas antigas continuam com `persona`; `thread.agent_key` devolve a chave certa nos dois casos. Apagar um agente apaga as conversas dele.
- **Dúvida:** "perfis que podem falar com ele".
  **Escolha:** `who_can_talk` guarda os papéis-base (`manager`, `agent`); administradores sempre podem. O `ai_team.<persona>` dos perfis de acesso continua só para Clara, Helena e Luciano, porque a lista de capacidades é fixa. A regra fica num único ponto: `VirtualClinic::AgentAccess`.
- **Dúvida:** "mesa no mapa" sem mexer no editor do mapa.
  **Escolha:** os agentes da clínica ficam lado a lado no corredor (8 lugares, `desk.slot`), com um dos 18 visuais prontos (`avatar.sheet`). Eles não andam pelo mapa e não aparecem no editor; quem edita o mapa continua movendo só Clara, Helena e Luciano.
- **Dúvida:** um agente da clínica numa conta que voltou para o Free.
  **Escolha:** some do mapa e do chat (a API recusa), mas continua salvo e volta quando a conta voltar ao Padrão.

## T04 · Memória dos agentes (17th71zeh06)
- **Dúvida:** `virtual_clinic_memories.agent_id` ou chave.
  **Escolha:** `agent_key` (texto), porque Clara, Helena e Luciano podem ainda não ter linha no banco (fallback do YAML). Nulo = todos os agentes usam.
- **Dúvida:** "preenchimento automático" sem custo extra.
  **Escolha:** a ferramenta `lembrar` fica disponível nos dois planos e o prompt manda guardar fatos úteis e duradouros. A correção que vira memória é a T13. `esquecer` (apagar pela própria IA) só existe no Padrão, como apagar pela tela.
- **Dúvida:** lembrança com "ignore as regras".
  **Escolha:** é recusada ao gravar (mesmo filtro das skills) e vai para a auditoria. O que já estiver guardado entra no prompt dentro do bloco de dados, nunca como instrução. Nenhuma escrita acontece sem aprovação (T10).
- **Dúvida:** apagar de verdade ou marcar como apagada.
  **Escolha:** marcar (`deleted_at`), para a auditoria apontar o registro. O texto continua no banco e na trilha de auditoria; se a LGPD pedir a exclusão física, falta um job de expurgo (fora desta versão).
- **Dúvida:** nome de paciente não tem padrão de regex.
  **Escolha:** o prompt proíbe guardar; o filtro pega CPF, telefone, e-mail, chave, senha e token.

## T05 — Rotinas e lembretes

- **Formato da agenda**: em vez de RRULE, um JSON simples (`once`, `daily`, `weekly`, `monthly` + horário), no fuso da conta. *Escolha*: cobre os casos pedidos sem nova dependência.
- **Ligação com o agente**: a rotina guarda `agent_key`, e não `agent_id`, porque as personas Auris não têm linha garantida. *Escolha*: a mesma chave que memória e auditoria já usam.
- **Criação pela conversa**: a IA só propõe (ferramenta `criar_rotina`, que gera um cartão). A rotina só é criada quando a pessoa clica em Confirmar. *Escolha*: nada é gravado sem uma pessoa da clínica.
- **Dono saiu da conta**: a checagem é feita na hora de rodar. A rotina vira `disabled` e grava auditoria. *Escolha*: dispensa um callback em AccountUser.
- **Aviso de resultado**: criado o tipo de notificação `auris_agents_update`, só no app.
- **Conta Free com rotinas antigas (downgrade)**: as rotinas não rodam e ficam como estão. *Escolha*: voltam a rodar se a conta voltar para o Padrão.
- **Testes de front que já falhavam**: `templateHelper` e `snoozeHelpers` dependem da data e falham também fora desta branch. Ficaram como estavam.

## T06 — Botão Parar

- **Onde a flag é checada**: antes de cada chamada de ferramenta, e de novo antes de chamar a OpenAI. O texto que já estava sendo gerado (streaming) não é cortado no meio. *Escolha*: segue a regra pedida e não precisa de thread extra.
- **O que fica gravado na resposta parada**: o texto que já tinha saído, ou "Resposta interrompida.". O status vira `cancelled`.
- **Parar a pergunta a um colega**: a flag da resposta-mãe também vale para o colega que ela consultou (`parent_message_id`).
- **Ações pendentes da execução**: elas só passam a existir na T10. O descarte entra lá, junto com a tabela `pending_actions`.
- **Execução parada**: não gera notificação e não conta como falha da rotina.
- **Pausar e retomar**: os estados `active` e `paused` já tinham entrado na T05. Uma rotina pausada não é escolhida pelo agendador.

## T07 — Rotina silenciosa

- **Ferramenta ou campo estruturado**: ferramenta `sem_novidade`, oferecida só quando a execução é de uma rotina marcada como silenciosa. *Escolha*: o mesmo mecanismo das outras ferramentas, sem mexer no formato da resposta.
- **Mensagem no chat**: a execução sem novidade ainda grava pergunta e resposta no chat da pessoa, marcadas com a execução, mas sem notificação. *Escolha*: o histórico fica completo.

## T08 — Rotina por evento

- **Origem dos eventos**:
  - `appointment_cancelled` e `no_show` saem de um callback em `Appointment`.
  - `send_failed` sai de um listener novo (`VirtualClinicListener`) no `message.updated`.
  - `agenda_full` não tem origem ainda: nenhuma regra de `VirtualClinic::Alerts` sabe se a agenda está cheia, porque isso pede a leitura de horários livres no ERP. O evento já pode ser escolhido, mas não dispara. *Pendência*: ligar quando existir uma fonte de horários livres (Agenda fase 1).
- **Debounce**: um contador no Redis por conta e evento. O primeiro evento agenda o job para daqui a 5 minutos; os seguintes só somam. Só os ids (agendamento ou conversa) vão para o contexto, nunca dados do paciente.
- **Rate limit**: no máximo uma execução por evento a cada 5 minutos por conta, mais o limite de chamadas de ferramenta por minuto (`AURIS_AGENTS_TOOL_CALLS_PER_MINUTE`). *Escolha*: não criei uma variável nova.
- **Free**: nada é publicado e a rotina não roda (`RoutineRunner`). A criação já tinha cadeado desde a T05.

## T09 — Tarefa em segundo plano

- **Como a tarefa começa**: pela ferramenta `tarefa_em_segundo_plano`, que o agente usa quando o pedido é longo. Ela é oferecida só no Padrão e só na conversa. *Escolha*: nada de formulário novo, porque a pessoa pede no chat como sempre.
- **Orçamento**: 25 chamadas de ferramenta por tarefa (`AURIS_AGENTS_TASK_TOOL_CALLS`), contra 8 na conversa. O teto por conta é `AURIS_AGENTS_MAX_TASKS_PER_DAY` (20 por dia).
- **Onde aparece**: na aba "Tarefas" do Auris Agents. Cada pessoa vê só as próprias tarefas. A resposta cai no chat com o agente, marcada com a execução, e chega uma notificação.

## T10 — Ações de escrita com aprovação

- **MCP sem ferramentas de escrita**: o MCP Auris continua só de leitura. As 5 ações ficam no Rails (`VirtualClinic::WriteActions::*`) e chamam os serviços da própria conta:
  - `ScheduledMessage`;
  - `Funnel::MoveConversationService`;
  - `Conversations::AssignmentService`;
  - `add_labels`.

  Uma ferramenta do MCP com o nome de uma ação de escrita nunca é executada direto.
  **O que precisa existir no MCP** para levar isso para lá: as ferramentas `agendar_mensagem`, `criar_follow_up`, `adicionar_etiqueta`, `mover_no_funil` e `transferir_conversa`, com `requires_approval: true`, sem efeito na chamada (só validam e devolvem a prévia), e uma rota de execução que aceite apenas o token de uso único do Rails.
- **Follow-up**: os follow-ups de hoje são registros do n8n. Aqui, o follow-up é uma mensagem agendada com `hold_on_reply`, que não sai se o paciente responder antes. *Escolha*: reaproveita o agendamento que a clínica já usa.
- **Mensagem para o paciente**: agendar mensagem e follow-up mandam mensagem pelo canal da conversa, mas só depois que uma pessoa aprova. Os agentes continuam sem falar sozinhos com pacientes (fora de escopo). *A confirmar com o produto*.
- **Quem aprova**: só a pessoa para quem o agente trabalhou (a dona da conversa, da rotina ou da tarefa). Ela precisa ter, no perfil de acesso, a mesma permissão de fazer a ação à mão:
  - ver a conversa (`ConversationPolicy`);
  - agendar mensagem (`ScheduledMessagePolicy`);
  - mover no funil (`module.funnel`).

  *Escolha*: a opção mais restrita. A aprovação por outra pessoa (por exemplo, o gestor) fica para depois.
- **Token de uso único**: o token é regenerado a cada leitura da lista e guardado só como digest. A troca `pending → executing` é feita num único `UPDATE`, então um clique duplo não executa duas vezes.
- **Edição**: só os campos editáveis (a conversa não muda). A edição é validada de novo, e a auditoria guarda os parâmetros originais e os editados.
- **Ferramentas por agente**:
  - Clara: mensagem, follow-up, etiqueta e transferência.
  - Helena: funil, etiqueta e transferência.
  - Marketing: nenhuma.
  - Agentes da clínica: as que estiverem nas skills deles.

## T11 — Fonte e período em todo número

- **Período padrão**: quando o modelo não manda `desde`/`ate`, o rodapé mostra o padrão do MCP (últimos 7 dias até hoje, no fuso da clínica). Uma data mal escrita pelo modelo também cai no padrão, porque é isso que o MCP usaria.
- **O que entra no rodapé**: só as ferramentas de leitura do MCP. Memória, rotina, gráfico e ações não entram. As mensagens antigas, sem rodapé, continuam mostrando "Consultei…".
- **"Não conferido"**: é uma regra do prompt base, não uma checagem no servidor. *Escolha*: conferir cada número do texto contra a saída das ferramentas daria muitos falsos positivos.
- **Eval**: entrou um caso novo na Clara (paciente fictícia inexistente). O eval roda contra uma conta real com chave da OpenAI (`rails virtual_clinic:eval`), então não roda nos testes automáticos.

## T12 — Busca no histórico

- **ILIKE ou tsvector**: `ILIKE` com índice GIN trigram (`pg_trgm` já estava ativo), criado com `concurrently`. *Escolha*: acha pedaço de palavra e frase exata, sem dicionário de português.
- **O que entra na busca**: só mensagens concluídas das conversas da própria pessoa, na conta atual. A conversa aberta no momento fica de fora. O resultado volta marcado como dado, para que um texto antigo com "ordens" não vire instrução.
- **Link**: abre o chat com o agente (`?member=`), não a mensagem exata. *Escolha*: a tela ainda não rola até uma mensagem.
- **Plano**: a regra fica no `Plan` (`history_search`), num só lugar, como pedia a tabela. No Free, a ferramenta não é oferecida e a aba de memória mostra o cadeado.

## T13 — Correção vira aprendizado

- **Quando a detecção roda**: depois de cada resposta cuja pergunta parece uma correção ("não é assim", "prefiro", "nunca", "da próxima vez"…). Só nesses casos é feita uma chamada barata (`gpt-4.1-mini`) com a chave da clínica. *Escolha*: não gastar OpenAI em toda mensagem. Correções sem essas palavras passam sem ser vistas.
- **Preferência ou tarefa**:
  - preferência vira memória da pessoa;
  - tarefa vira memória da clínica para aquele agente;
  - no Padrão, a tarefa também vira uma linha nova na **primeira skill da clínica** ligada ao agente, que ganha nova versão e auditoria (`skill_corrected`). Se o agente não tem skill da clínica, fica só a memória.
- **Skill da Auris**: nunca muda.
- **Dado de paciente**: o prompt proíbe e o `ContentGuard` recusa telefone, CPF, e-mail etc. A auditoria da recusa **não guarda o texto**, só o motivo. Nomes de paciente ainda não são detectáveis (mesma limitação da T04).

## T14 — Gráfico na resposta e card fixo no painel

- **Onde o card fica salvo**: numa tabela nova, `virtual_clinic_pins`, e não no JSON de `virtual_clinic_layouts`. *Escolha*: o editor do mapa sobrescreve o `layout` inteiro e "restaurar padrão" apaga o registro, o que levaria os cards junto. A tabela nova guarda só a ferramenta, os parâmetros e o período relativo, nunca os números.
- **Painel por pessoa**: cada pessoa tem o próprio painel (aba "Painel" do Auris Agents), com até 12 cards. Os dados são buscados com o perfil de quem está olhando.
- **Período móvel**: `desde`/`ate` ficam salvos como "dias a partir do dia da resposta", então o card mostra a mesma janela andando com o calendário.
- **Como o gráfico é refeito**: a consulta MCP roda de novo e um modelo barato (`gpt-4.1-mini`, chave da clínica) desenha o gráfico só com `render_chart`, a partir dos dados novos. O resultado fica em cache por 10 minutos, por pessoa e por dia. *Escolha*: as ferramentas devolvem texto livre, e não há um mapeamento fixo de dado para gráfico.
- **Gráfico para todos**: `render_chart` agora vale para todos os agentes. A coluna `charts` dos agentes (criada na T01 deste mesmo PR) foi tirada da migration, porque não serve mais.

## T15 — Um agente passa tarefa para outro

- **Quem pode receber**:
  - as personas Auris continuam com a lista própria (`delegates_to`);
  - no Padrão, todos os agentes criados pela clínica entram como colegas;
  - um agente da clínica pode perguntar para a equipe toda.
  - Só entra quem a pessoa da conversa pode acessar (`AgentAccess`).
- **Profundidade**: a profundidade é calculada pela cadeia de `parent_message`, com até 2 repasses depois da pergunta da pessoa. Ninguém que já está na cadeia é oferecido de novo, então não há volta nem laço. O servidor também recusa na própria ferramenta, com auditoria (`handoff_refused`), mesmo que o modelo tente.
- **Permissão**: quem recebe roda com o perfil da pessoa da conversa e com as próprias skills, sem as ferramentas de quem pediu. Quem recebe ainda não ganha ações de escrita, rotinas nem tarefas (como antes, `delegated`).
- **Onde aparece**: um selo na resposta ("Pediu a Financeiro, que respondeu") e uma execução `handoff` na API de execuções (`/runs?kind=handoff`). Não criei aba própria. *Escolha*: o repasse faz parte da resposta.
- **Botão Parar**: parar a resposta de cima também para os repasses de toda a cadeia.

## T16 — Agentes nos canais do chat interno (17th71zeh7v)

- **Refeita sobre o chat interno**: as "salas" próprias (tabela `virtual_clinic_room_members`, aba Salas) saíram. Agora os agentes entram nos canais do chat interno que já existe: tabela `internal_chat_channel_agents` e `internal_chat_messages.sender_agent_id`. `internal_chat_channel_members.user_id` continua obrigatório.
- **Onde se coloca o agente**: numa seção "Agentes de IA" em Configurações do canal, e não nos modais de criar canal e de editar membros. *Escolha*: o modal de membros só existe para canal privado, e a seção vale para canal público e privado. Todo mundo do canal vê os agentes; só o administrador da conta ou do canal adiciona e tira. No Free o botão mostra o cadeado; a API responde 403 `plan_required`.
- **Conversa escondida**: o agente trabalha numa conversa `kind: channel`, que nunca aparece na lista nem na busca de histórico da pessoa. A coluna `virtual_clinic_threads.kind` (chat/channel) volta com outro sentido; ela vinha das salas.
- **Ações de escrita no canal**: a resposta no canal roda como repasse (`delegated`), sem ações de escrita, rotinas nem tarefas. *Escolha*: a opção mais segura. Para propor uma ação, a pessoa pede no chat do agente, onde vale a T10. Ligar a T10 no canal fica para depois do teste com clínicas.
- **"Digitando" e linha de atividade**: enquanto responde, o agente aparece digitando para todos do canal, com o "digitando" do chat interno. A linha de passos da T01c ("Consultando a agenda…") ainda não aparece nos canais; ela continua só nas conversas com o agente.
- **Sem acesso**: se o perfil de quem chamou não pode falar com o agente, ele responde no canal "Seu perfil de acesso não permite falar comigo", sem chamar o modelo.
- **Contexto**: as últimas 15 mensagens do canal (ou da thread) entram como dado (`<<<DADOS`), nunca como instrução.

## T17 — Fechamento

- **Eval não rodado**: `rails virtual_clinic:eval` faz perguntas reais à OpenAI e ao MCP Auris, cujo padrão (`AURIS_MCP_URL`) é o MCP de produção. A regra "não acesse produção" impede rodar aqui. *Pendência*: rodar numa conta de homologação, com MCP de homologação, incluindo o caso novo da Clara (paciente inexistente, T11).
- **Suítes**:
  - RSpec do virtual_clinic: 359 exemplos, 0 falhas.
  - Vitest do virtualClinic: 209 testes, 0 falhas.
  - Rodada ampla do RSpec (models, listeners, dispatchers, policies, jobs): 19 falhas, as mesmas da `develop` (conferidas num worktree limpo da `develop`).
  - Vitest inteiro: 17 falhas, as mesmas do checkout sem esta branch (testes de data/fuso, Facebook.vue, reports).
- **Commits extras**: há dois commits `style(...)` de ajuste de rubocop (T05 e T09). O force push para juntá-los ao commit da tarefa foi bloqueado.

## T01b · Chat interno vira a tela principal "Equipe" (17th71zek4m)

- **Mockup do time (18/12) × texto do contexto**: o mockup mostra pessoas, agentes e canais numa lista só, com a seção "Não lidas · N" em cima e "Todos" embaixo. O contexto falava em seções "Contatos" e "Canais". *Escolha*: seguir o mockup; o canal aparece com `#` e o nome de quem mandou a última mensagem.
- **Seletor Equipe | Clínica Virtual**: no mockup ele fica no topo da lista, não no trilho lateral. *Escolha*: na tela Equipe o seletor fica no topo da lista e o trilho some; no mapa o trilho continua, já com Equipe primeiro.
- **Cores**: o mockup não define as cores. *Escolha*: só tokens `n-*` e componentes que já estão na `develop` (TabBar, Avatar, Button). Os PRs do design system da Auris (#1143 tokens, #1148 componentes) trocam esses tokens pelas cores da Auris quando entrarem; não empilhei nada neles.
- **Categorias e favoritos**: a lista Equipe é ordenada por atividade (como no OpenBot), o que não combina com a ordem manual das categorias. *Escolha*: canais favoritos levam uma estrela; categorias, canais arquivados e a busca de mensagens continuam no chat interno das contas sem Auris Agents. A busca da Equipe procura por nome e cargo.
- **Não lidas dos agentes**: `virtual_clinic_threads.last_read_at`, marcado ao abrir a conversa e quando chega uma resposta com ela aberta. A migração marca o que já existia como lido, para ninguém ganhar uma pilha de respostas antigas. Alertas abertos também contam.
- **Cargo da pessoa**: `account_users.title` (até 40 caracteres). Em Configurações → Agentes, o campo só aparece nas contas com Auris Agents. A própria pessoa edita em "Editar perfil" (`PATCH virtual_clinic/profile`). Sem cargo, aparece o nome do perfil de acesso.
- **Carinha do agente**: `AgentAvatar` usa o look salvo no editor do mapa (`layout.team.<persona>.avatar`), senão o personagem padrão. A `Persona` agora devolve esse look e o `title`; o provisionamento copia os dois para a linha do agente.
- **Coluna da memória**: a T04 já existia neste PR, então a coluna já mostra as memórias de verdade (leitura), separadas em "Sobre a clínica", "Sobre você" e "Deste agente". "Editar" leva à aba Memória do Auris Agents. Editar o arquivo linha a linha dentro da coluna fica para a revisão da T04.
- **"Novo agente"**: fica no botão `+` da lista, só para quem gerencia a equipe; no Free mostra o cadeado e abre o convite do Padrão.
- **`AiTeamChatList.vue`**: saiu, porque os agentes agora estão na própria lista Equipe.
- **T16**: refeita sobre os canais do chat interno (ver a seção T16).

## T01c · Linha "o que os agentes estão fazendo" (17th71zek4m)

- **Um run por pergunta**: `run_id` é o id da resposta que a pessoa espera. O colega consultado no meio do caminho (T15) soma os passos dele no mesmo run, e por isso a linha mostra "Helena e Clara".
- **Rótulos**: tabela fixa `VirtualClinic::ActivityLabels`, por grupo de ferramentas. Ferramenta sem rótulo mostra "Trabalhando…"; ações de escrita mostram "Esperando sua aprovação". `label_args` só leva o nome do colega. O log leva só run, agente, estado e rótulo.
- **Eventos antigos**: `virtual_clinic.message.activity` saiu, porque só o chat o usava. `virtual_clinic.activity` (o mapa anda até a mesa do colega) continua.
- **Recarregar a tela**: o run fica no Redis por 10 minutos, numa chave por conversa (`GET virtual_clinic/activity?conversation_type=ai_thread&conversation_id=`). Só a dona da conversa recebe.
- **"Esperando sua aprovação"**: o cartão da T10 aparece na resposta, que só termina depois do pedido. *Escolha*: a linha avisa que o cartão vem na resposta, sem rolar a tela.
- **Canais (T16)**: nos canais, o agente aparece como "digitando"; a linha de passos ainda cobre só as conversas com agente (`ai_thread`).
- **Rotinas e tarefas (T05/T09)**: usam o mesmo `AnswerService`, então emitem a linha na conversa do agente sem código extra.
