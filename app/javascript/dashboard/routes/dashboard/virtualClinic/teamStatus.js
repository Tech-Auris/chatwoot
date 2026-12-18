// Each AI teammate shows its "faces", each one on or off on its own:
// - attendance (only Clara): serving patients through the n8n secretary,
//   paid by us, from the live status. The Clínica virtual only reads it;
// - assistant: talking to the teammate here, which needs the AI assistant
//   (MCP) and the clinic's OpenAI key, and an access profile that lets the
//   user talk to that teammate (`member.chat_access`, `member.chat_enabled`).
// Who can't talk to a teammate doesn't see its assistant face (Clara keeps her
// attendance for everyone).
const REASONS = {
  ai_not_found: 'AI_NOT_FOUND',
  openai_key: 'MISSING_OPENAI',
  mcp: 'MISSING_MCP',
};

const attendance = status => ({
  key: 'attendance',
  on: status?.secretary?.on_duty !== false,
  reason: status?.secretary?.off_duty_reason || null,
});

const memberOf = (persona, aiTeam) =>
  aiTeam?.members?.find(member => member.persona === persona);

// Where the administrator goes to turn on the chat with the AI team, when the
// MCP or the OpenAI key is missing.
const MISSING_ACTIONS = {
  mcp: {
    label: 'VIRTUAL_CLINIC.AI_TEAM.ENABLE_MCP',
    hint: 'VIRTUAL_CLINIC.AI_TEAM.MISSING_MCP',
    to: { name: 'settings_integrations_mcp' },
  },
  openai_key: {
    label: 'VIRTUAL_CLINIC.AI_TEAM.CONFIGURE_OPENAI',
    hint: 'VIRTUAL_CLINIC.AI_TEAM.MISSING_OPENAI',
    to: {
      name: 'settings_applications_integration',
      params: { integration_id: 'openai' },
    },
  },
};

export const missingActionFor = (chatMissing, t) => {
  const action = MISSING_ACTIONS[chatMissing];
  return action
    ? { label: t(action.label), hint: t(action.hint), to: action.to }
    : null;
};

// Whether the user can talk to this teammate right now.
export const canChat = (persona, aiTeam) =>
  memberOf(persona, aiTeam)?.chat_enabled === true;

const assistant = (member, aiTeam) => ({
  key: 'assistant',
  on: member.chat_enabled === true,
  reason: aiTeam?.chat_missing || null,
});

export const faces = (persona, status, aiTeam) => {
  const member = memberOf(persona, aiTeam);
  return [
    ...(persona === 'secretary' ? [attendance(status)] : []),
    ...(member?.chat_access ? [assistant(member, aiTeam)] : []),
  ];
};

// Faded only when every face of the teammate is off.
export const isFaded = (persona, status, aiTeam) => {
  const list = faces(persona, status, aiTeam);
  return list.length > 0 && list.every(face => !face.on);
};

const detail = (face, status, t) => {
  if (!face.on) {
    return REASONS[face.reason]
      ? t(`VIRTUAL_CLINIC.FACES.REASONS.${REASONS[face.reason]}`)
      : face.reason;
  }
  // The green dot already says the assistant is on.
  if (face.key === 'assistant') return '';
  const { active_conversations: active, in_follow_up: followUps } =
    status?.secretary || {};
  return active || followUps
    ? t('VIRTUAL_CLINIC.FACES.SERVING', { active, followUps })
    : t('VIRTUAL_CLINIC.FACES.IDLE');
};

// "Atendimento · atendendo 3 · 1 em follow-up", "Assistente"…
// The attendance line waits for the live status.
export const faceLines = (persona, status, aiTeam, t) =>
  faces(persona, status, aiTeam)
    .filter(face => face.key !== 'attendance' || status?.secretary)
    .map(face => {
      const label = t(`VIRTUAL_CLINIC.FACES.${face.key.toUpperCase()}`);
      const text = detail(face, status, t);
      return {
        key: face.key,
        on: face.on,
        text: text ? `${label} · ${text}` : label,
      };
    });

// Money in the marketing teammate's status (R$ 85,40).
export const formatReais = value =>
  value.toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });

// The role of a teammate as shown under its name: Clara, Helena and Luciano
// have it translated; an agent the clinic created brings its own.
export const roleText = (member, t) =>
  member.origin === 'clinic'
    ? member.role || ''
    : t(`VIRTUAL_CLINIC.PERSONAS.${member.persona.toUpperCase()}`);

// What the teammate takes care of, under its name in the chat.
export const subtitleText = (member, t) =>
  member.origin === 'clinic'
    ? member.scope || ''
    : t(`VIRTUAL_CLINIC.CHAT.SUBTITLE.${member.persona.toUpperCase()}`);
