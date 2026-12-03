import { fromUnixTime, isToday } from 'date-fns';
import { messageStamp } from 'shared/helpers/timeHelper';
import { AUTOMATION_ACTION_TYPES } from 'dashboard/routes/dashboard/settings/automation/constants';

// Human texts for the "Fluxo" panel of a conversation. `i18n` is `{ t, te }`
// from vue-i18n; the event `data` already carries the names (flow, block,
// option), so the history reads the same after the flow is edited or deleted.
const PREFIX = 'FLOW_CONVERSATION';
const CONTENT_LIMIT = 120;

export const formatFlowTime = timestamp => messageStamp(timestamp, 'HH:mm');

const truncate = text => {
  const value = String(text ?? '');
  return value.length > CONTENT_LIMIT
    ? `${value.slice(0, CONTENT_LIMIT)}…`
    : value;
};

// Translates `<group>.<VALUE>` and falls back to the raw value, so a new
// backend value shows up as-is instead of the i18n key.
const label = ({ t, te }, group, value) => {
  if (!value) return '';
  const key = `${PREFIX}.${group}.${String(value).toUpperCase()}`;
  return te(key) ? t(key) : String(value);
};

const originLabel = (i18n, startedBy, triggerType) =>
  startedBy === 'trigger' && triggerType
    ? label(i18n, 'TRIGGER_TYPES', triggerType)
    : label(i18n, 'STARTED_BY', startedBy);

export const endedReasonText = (i18n, execution) =>
  execution.ended_reason
    ? label(i18n, 'ENDED_REASONS', execution.ended_reason)
    : label(i18n, 'ENDED_STATUS', execution.status);

const waitingForText = (i18n, waitingFor, dueAt) => {
  if (waitingFor === 'time') {
    return i18n.t('FLOW_CONVERSATION.WAITING_FOR.TIME', {
      time: dueAt ? formatFlowTime(dueAt) : '',
    });
  }
  return label(i18n, 'WAITING_FOR', waitingFor);
};

// "Ações" runs every Automations action: the flow's own wording first, then the Automations'.
const crmActionLabel = (i18n, actionName) => {
  const key = `${PREFIX}.CRM_ACTIONS.${String(actionName).toUpperCase()}`;
  if (i18n.te(key)) return i18n.t(key);
  const type = AUTOMATION_ACTION_TYPES.find(item => item.key === actionName);
  return type ? i18n.t(`AUTOMATION.ACTIONS.${type.label}`) : actionName;
};

const transferredBy = (i18n, { by, by_name: byName }) => {
  const byLabel = label(i18n, 'TRANSFERRED_BY', by);
  return byName ? `${byLabel} (${byName})` : byLabel;
};

const EVENT_PARAMS = {
  started: (i18n, data) => ({
    flowName: data.flow_name,
    origin: originLabel(i18n, data.started_by, data.trigger_type),
  }),
  start_ignored: (i18n, data) => ({
    flowName: data.flow_name,
    reason: label(i18n, 'START_IGNORED_REASONS', data.reason),
  }),
  node_entered: (_, data) => ({ nodeName: data.node_name }),
  message_sent: (_, data) => ({
    nodeName: data.node_name,
    content: truncate(data.content),
  }),
  reply_received: (_, data) => ({ content: truncate(data.content) }),
  option_matched: (_, data) => ({
    nodeName: data.node_name,
    optionTitle: data.option_title,
  }),
  invalid_reply: (_, data) => ({
    nodeName: data.node_name,
    attempt: data.attempt,
  }),
  attribute_saved: (_, data) => ({
    key: data.key,
    value: truncate(data.value),
  }),
  branch_taken: (_, data) => ({
    nodeName: data.node_name,
    branchName: data.branch_name,
  }),
  crm_action: (i18n, data) => ({
    actionName: crmActionLabel(i18n, data.action_name),
  }),
  crm_action_failed: (i18n, data) => ({
    actionName: crmActionLabel(i18n, data.action_name),
    error: data.error,
  }),
  http_request: (_, data) => ({
    method: data.method,
    url: data.url,
    status: data.status,
    duration: data.duration_ms,
    error: data.error,
    batch: data.batch,
    batches: data.batches,
  }),
  secretary_unavailable: (i18n, data) => ({
    reason: label(i18n, 'SECRETARY_UNAVAILABLE_REASONS', data.reason),
  }),
  secretary_transferred: (i18n, data) => ({
    by: transferredBy(i18n, data),
    nextNodeName: data.next_node_name,
  }),
  inbox_switched: (_, data) => ({ inboxName: data.inbox_name }),
  end_error: (_, data) => ({ message: data.message || '—' }),
  subflow_started: (_, data) => ({ flowName: data.flow_name }),
  subflow_finished: (i18n, data) => ({
    flowName: data.flow_name,
    status: label(i18n, 'ENDED_STATUS', data.status),
  }),
  subflow_failed: (i18n, data) => ({
    reason: label(i18n, 'SUBFLOW_FAILED_REASONS', data.reason),
  }),
  audience_loaded: (_, data) => ({ total: data.total }),
  waiting: (i18n, data) => ({
    waitingFor: waitingForText(i18n, data.waiting_for, data.due_at),
  }),
  finished: (i18n, data) => ({
    reason: label(i18n, 'ENDED_REASONS', data.reason),
  }),
};

// Some kinds read differently depending on the outcome.
const eventKey = ({ kind, data }) => {
  if (kind === 'http_request' && data.batch) {
    return data.error || data.status >= 300
      ? 'HTTP_REQUEST_BATCH_FAILED'
      : 'HTTP_REQUEST_BATCH';
  }
  if (kind === 'http_request' && data.error) return 'HTTP_REQUEST_FAILED';
  if (kind === 'secretary_transferred' && !data.next_node_name) {
    return 'SECRETARY_TRANSFERRED_TO_TEAM';
  }
  return kind.toUpperCase();
};

export const flowEventText = (i18n, event) => {
  const data = event.data || {};
  const key = `${PREFIX}.EVENTS.${eventKey({ kind: event.kind, data })}`;
  if (!i18n.te(key)) return event.kind;

  const params = EVENT_PARAMS[event.kind]?.(i18n, data) || {};
  return i18n.t(key, params);
};

const FAILED_KINDS = [
  'crm_action_failed',
  'secretary_unavailable',
  'end_error',
  'subflow_failed',
];
const FAILED_END_REASONS = ['error', 'loop_limit', 'ended_with_error'];

export const isFailedFlowEvent = ({ kind, data }) =>
  FAILED_KINDS.includes(kind) ||
  (kind === 'http_request' &&
    (Boolean(data?.error) || (Boolean(data?.batch) && data.status >= 300))) ||
  (kind === 'finished' && FAILED_END_REASONS.includes(data?.reason));

// One line of an execution timeline ("14:32" today, "29 nov, 14:32" before),
// shared by the conversation panel and the editor's Executions tab.
export const flowTimelineItem = (i18n, event, dateLocale) => ({
  id: event.id,
  nodeId: event.node_id || null,
  time: isToday(fromUnixTime(event.created_at))
    ? formatFlowTime(event.created_at)
    : messageStamp(event.created_at, 'd MMM, HH:mm', dateLocale),
  text: flowEventText(i18n, event),
  failed: isFailedFlowEvent(event),
});

export const isWithSecretary = execution =>
  execution?.waiting_for === 'secretary';

// The run took over the conversation (AI off) to talk to the patient: "Em fluxo". Runs in the
// background and the Secretária block are not.
export const isConductingFlow = execution => execution?.takeover === true;

// The conversation's `flow_execution` is only the run holding it or parked on the Secretária.
export const holdsConversation = execution =>
  isConductingFlow(execution) || isWithSecretary(execution);

export const executionSituation = ({ t }, execution) => {
  if (execution.waiting_for === 'secretary') {
    return t('FLOW_CONVERSATION.SITUATION.SECRETARY');
  }
  if (execution.waiting_for === 'reply') {
    return t('FLOW_CONVERSATION.SITUATION.WAITING_REPLY');
  }
  if (execution.waiting_for === 'time' && execution.due_at) {
    return t('FLOW_CONVERSATION.SITUATION.WAITING_UNTIL', {
      time: formatFlowTime(execution.due_at),
    });
  }
  return t('FLOW_CONVERSATION.SITUATION.RUNNING');
};

// What happens next: the deadline of the current wait, or where the
// conversation goes when the Secretária transfers.
export const executionNextStep = ({ t }, execution) => {
  if (execution.waiting_for === 'secretary') {
    return execution.next_on_transfer
      ? t('FLOW_CONVERSATION.CURRENT.ON_TRANSFER', {
          name: execution.next_on_transfer.name,
        })
      : t('FLOW_CONVERSATION.CURRENT.ON_TRANSFER_TEAM');
  }
  if (!execution.due_at) return '';

  const time = formatFlowTime(execution.due_at);
  if (execution.waiting_for === 'reply') {
    return t('FLOW_CONVERSATION.CURRENT.TIMEOUT_REPLY', { time });
  }
  if (execution.waiting_for === 'time') {
    return t('FLOW_CONVERSATION.CURRENT.TIMEOUT_TIME', { time });
  }
  return '';
};
