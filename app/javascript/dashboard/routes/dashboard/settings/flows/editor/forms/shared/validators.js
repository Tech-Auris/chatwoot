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
