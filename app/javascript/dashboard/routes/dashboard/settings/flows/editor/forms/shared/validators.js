import { validateSingleFilter } from 'dashboard/helper/validations';
import { MAX_WAIT_MINUTES } from './defaults';

const UNIT_MINUTES = { minutes: 1, hours: 60, days: 24 * 60 };

export const waitDurationMinutes = ({ amount, unit }) =>
  Number(amount || 0) * (UNIT_MINUTES[unit] || 1);

export const isWaitTooLong = data =>
  data.mode === 'duration' && waitDurationMinutes(data) > MAX_WAIT_MINUTES;

export const isWaitAmountInvalid = data =>
  data.mode === 'duration' && !(Number(data.amount) > 0);

// The URL may carry variables (`https://api.clinica.com/{{contact.id}}`); only
// the scheme is checked here, the private-host check is the backend's.
export const isHttpsUrl = url => /^https:\/\/[^\s/]+/i.test((url || '').trim());

// The body is JSON with Liquid tokens. A token stands for a value, so it is
// swapped for a number before parsing: `"{{contact.name}}"` stays a string and
// `{{contact.id}}` becomes a number. An empty body is valid (GET).
export const isValidJsonBody = body => {
  if (!body || !body.trim()) return true;
  try {
    JSON.parse(body.replace(/{{[^}]*}}/g, '0'));
    return true;
  } catch (error) {
    return false;
  }
};

// Question and menu blocks of the flow, whose answers other blocks can read.
export const answerNodes = (flow, currentNodeId = null) =>
  (flow?.draft_graph?.nodes || []).filter(
    node =>
      ['question', 'menu'].includes(node.type) && node.id !== currentNodeId
  );

export const buildWebhookBodyTemplate = (flow, currentNodeId = null) => {
  const answers = {};
  answerNodes(flow, currentNodeId).forEach(node => {
    answers[node.data?.name || node.id] = `{{flow.answers.${node.id}}}`;
  });
  return JSON.stringify(
    {
      contact: {
        name: '{{contact.name}}',
        phone_number: '{{contact.phone_number}}',
        email: '{{contact.email}}',
      },
      conversation: {
        id: '{{conversation.display_id}}',
        inbox: '{{inbox.name}}',
      },
      answers,
    },
    null,
    2
  );
};

// The Início types, in the order the picker shows them.
export const TRIGGER_TYPES = [
  'conversation_started',
  'keyword',
  'event',
  'pipeline_stage',
  'scheduled',
  'webhook',
  'manual',
];

// Triggers not started by the patient's message: the run may be outside the 24 h window.
export const OUTBOUND_TRIGGERS = [
  'manual',
  'event',
  'pipeline_stage',
  'scheduled',
  'webhook',
];

// "Agendado" runs for the contacts of at least one of these lists.
// Mirror of Flows::RunMode: a run without contact for the whole list ("Uma execução só").
export const ONCE_TRIGGERS = ['scheduled', 'manual'];
export const ONCE_TYPES = [
  'start',
  'settings',
  'sticky',
  'audience',
  'webhook',
  'wait',
  'end',
];
export const runsOnce = trigger =>
  ONCE_TRIGGERS.includes(trigger?.type) && trigger?.run_mode === 'once';

export const scheduleAudienceSize = (schedule = {}) =>
  ['label_ids', 'funnel_stage_ids', 'pipeline_stage_ids'].reduce(
    (total, key) => total + (schedule[key] || []).length,
    0
  );

// Fields of `flow.trigger` that block publishing, as `invalid_trigger` of Flows::GraphValidator.
// The server also checks the event as an automation rule and reports what it refuses in `kind`.
export const invalidTriggerFields = (trigger = {}) => {
  if (!TRIGGER_TYPES.includes(trigger.type)) return ['type'];
  if (trigger.type === 'keyword') {
    return (trigger.keywords || []).some(keyword => String(keyword).trim())
      ? []
      : ['keywords'];
  }
  if (trigger.type === 'pipeline_stage') {
    return (trigger.pipeline_stage_ids || []).length
      ? []
      : ['pipeline_stage_ids'];
  }
  if (trigger.type === 'event') {
    const event = trigger.event || {};
    const incomplete =
      !event.event_name ||
      (event.conditions || []).some(condition =>
        validateSingleFilter(condition)
      );
    return incomplete ? ['event'] : [];
  }
  if (trigger.type === 'scheduled') {
    const schedule = trigger.schedule || {};
    const fields = [];
    if (!/^\d{2}:\d{2}$/.test(schedule.time || ''))
      fields.push('schedule.time');
    if (!(schedule.days || []).length) fields.push('schedule.days');
    if (!runsOnce(trigger) && !scheduleAudienceSize(schedule)) {
      fields.push('schedule.audience');
    }
    return fields;
  }
  return [];
};

// Actions the "Ações" block edits with its own inputs: "Definir atributo" and "Limpar atributo"
// saved as `{ target, key }` rows (contact or conversation). A migrated automation's
// "Limpar atributo" keeps plain conversation keys and the Automations' input.
export const isFlowAttributeAction = action =>
  action?.action_name === 'set_custom_attribute' ||
  (action?.action_name === 'remove_custom_attribute' &&
    (action.action_params || []).every(param => param?.target));

// "Enviar mensagem privada" (`add_private_note`) needs text; mentions are optional.
export const isPrivateMessageBlank = action =>
  action?.action_name === 'add_private_note' &&
  !String(action.action_params?.[0] ?? '').trim();
