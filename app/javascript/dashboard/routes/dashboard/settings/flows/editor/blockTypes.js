import { validateActions } from 'dashboard/helper/validations';
import { AUTOMATION_ACTION_TYPES } from '../../automation/constants';
import { triggerSummary } from '../helpers';
import {
  isFlowAttributeAction,
  isPrivateMessageBlank,
} from './forms/shared/validators';
import { randomId } from './ids';

// Registry of every block type the editor knows. Canvas nodes, palette, panel and validator read
// from here, so a new block type only adds an entry. Labels are i18n keys under FLOW_EDITOR.

export const FIXED_NODE_IDS = ['start', 'settings'];
export const MAX_NODES = 150;
export const MAX_WAIT_MINUTES = 30 * 24 * 60;
export const STICKY_SIZE = { width: 260, height: 180 };
// Notes always sit behind the blocks and the arrows, even selected: Vue Flow lifts a
// selected node by 1000, which still leaves a note below everything else.
export const NOTE_Z_INDEX = -2000;
export const STICKY_COLORS = {
  amber: 'bg-n-amber-3 border-n-amber-6',
  blue: 'bg-n-blue-3 border-n-blue-6',
  teal: 'bg-n-teal-3 border-n-teal-6',
  ruby: 'bg-n-ruby-3 border-n-ruby-6',
  iris: 'bg-n-iris-3 border-n-iris-6',
  slate: 'bg-n-slate-3 border-n-slate-6',
};

export const CATEGORIES = [
  { key: 'messages', labelKey: 'FLOW_EDITOR.CATEGORIES.MESSAGES' },
  { key: 'logic', labelKey: 'FLOW_EDITOR.CATEGORIES.LOGIC' },
  { key: 'actions', labelKey: 'FLOW_EDITOR.CATEGORIES.ACTIONS' },
  { key: 'attendance', labelKey: 'FLOW_EDITOR.CATEGORIES.ATTENDANCE' },
  { key: 'end', labelKey: 'FLOW_EDITOR.CATEGORIES.END' },
];

const COLORS = {
  teal: {
    icon: 'text-n-teal-11',
    iconBg: 'bg-n-teal-3',
    accent: 'border-t-n-teal-9',
  },
  slate: {
    icon: 'text-n-slate-11',
    iconBg: 'bg-n-slate-3',
    accent: 'border-t-n-slate-9',
  },
  blue: {
    icon: 'text-n-blue-11',
    iconBg: 'bg-n-blue-3',
    accent: 'border-t-n-blue-9',
  },
  iris: {
    icon: 'text-n-iris-11',
    iconBg: 'bg-n-iris-3',
    accent: 'border-t-n-iris-9',
  },
  amber: {
    icon: 'text-n-amber-11',
    iconBg: 'bg-n-amber-3',
    accent: 'border-t-n-amber-9',
  },
  violet: {
    icon: 'text-n-violet-11',
    iconBg: 'bg-n-violet-3',
    accent: 'border-t-n-violet-9',
  },
  ruby: {
    icon: 'text-n-ruby-11',
    iconBg: 'bg-n-ruby-3',
    accent: 'border-t-n-ruby-9',
  },
};

const OUT = 'FLOW_EDITOR.OUTPUTS';

const isBlank = value => !String(value ?? '').trim();

const fieldIssue = (node, field, code = 'required_field', extra = {}) => ({
  level: 'error',
  code,
  node_id: node.id,
  handle: null,
  field,
  kind: null,
  ...extra,
});

const missingReference = (node, field, kind) =>
  fieldIssue(node, field, 'missing_reference', { kind });

// Reference lists are only checked once loaded; the server re-checks on publish.
const referenceMissing = (list, id) =>
  Array.isArray(list) && list.length > 0 && !list.some(item => item.id === id);

const noReplyOutput = {
  handle: 'no_reply',
  labelKey: `${OUT}.NO_REPLY`,
  optional: true,
  hintKey: `${OUT}.NO_REPLY_HINT`,
  unconnectedWarning: 'no_reply_default',
};

const optionOutputs = (items, fallbackKey) =>
  (items || []).map((item, index) => ({
    handle: `opt_${item.id}`,
    label: item.title,
    labelKey: fallbackKey,
    labelParams: { n: index + 1 },
  }));

const WAIT_UNIT_MINUTES = { minutes: 1, hours: 60, days: 24 * 60 };
const WAIT_UNIT_LABELS = {
  minutes: t => t('FLOW_EDITOR.UNITS.MINUTES'),
  hours: t => t('FLOW_EDITOR.UNITS.HOURS'),
  days: t => t('FLOW_EDITOR.UNITS.DAYS'),
};

const PRIVATE_HOST =
  /^(localhost|.*\.local|.*\.internal|127\.\d+\.\d+\.\d+|10\.\d+\.\d+\.\d+|192\.168\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+|169\.254\.\d+\.\d+|0\.0\.0\.0|\[?::1\]?)$/i;

export const isValidWebhookUrl = url => {
  try {
    const parsed = new URL(url);
    return parsed.protocol === 'https:' && !PRIVATE_HOST.test(parsed.hostname);
  } catch {
    return false;
  }
};

// "Ações" lists its actions by the names the Automations give them, except the flow's own ones.
const actionLabel = (action, t) => {
  if (action.action_name === 'set_custom_attribute') {
    return t('FLOW_BLOCKS.CRM_ACTION.ACTIONS.SET_CUSTOM_ATTRIBUTE');
  }
  if (action.action_name === 'add_private_note') {
    return t('FLOW_BLOCKS.CRM_ACTION.ACTIONS.ADD_PRIVATE_NOTE');
  }
  const type = AUTOMATION_ACTION_TYPES.find(
    item => item.key === action.action_name
  );
  return type ? t(`AUTOMATION.ACTIONS.${type.label}`) : action.action_name;
};

const ruleNeedsValues = rule =>
  !['is_present', 'is_not_present'].includes(rule.operator);

export const BLOCK_TYPES = {
  start: {
    category: 'fixed',
    icon: 'i-lucide-play',
    color: COLORS.teal,
    labelKey: 'FLOW_EDITOR.BLOCKS.START',
    form: 'StartForm',
    waits: null,
    hasTarget: false,
    defaultData: () => ({}),
    outputs: () => [{ handle: 'out', labelKey: `${OUT}.NEXT` }],
    summary: (_data, t, ctx = {}) => triggerSummary(ctx.flow?.trigger, t),
    validate: () => [],
  },
  settings: {
    category: 'fixed',
    icon: 'i-lucide-settings-2',
    color: COLORS.slate,
    labelKey: 'FLOW_EDITOR.BLOCKS.SETTINGS',
    form: 'SettingsForm',
    waits: null,
    hasTarget: false,
    defaultData: () => ({}),
    outputs: () => [],
    summary: (_data, t, ctx = {}) => {
      const settings = ctx.flow?.settings || {};
      return t('FLOW_EDITOR.SUMMARY.SETTINGS', {
        attempts: settings.max_attempts ?? '-',
        minutes: settings.no_reply?.timeout_minutes ?? '-',
      });
    },
    validate: () => [],
  },
  message: {
    category: 'messages',
    icon: 'i-lucide-message-square',
    color: COLORS.blue,
    labelKey: 'FLOW_EDITOR.BLOCKS.MESSAGE',
    form: 'MessageForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      inbox_id: null,
      messages: [
        {
          id: randomId(6),
          kind: 'text',
          content: '',
          blob_id: null,
          filename: null,
          file_type: null,
          delay_seconds: 0,
        },
      ],
    }),
    outputs: () => [{ handle: 'out', labelKey: `${OUT}.NEXT` }],
    summary: (data, t) => {
      const messages = data.messages || [];
      const first = messages[0];
      if (!first) return '';
      const text = first.kind === 'attachment' ? first.filename : first.content;
      if (messages.length === 1) return text || '';
      return t('FLOW_EDITOR.SUMMARY.MESSAGES_MORE', {
        text: text || '',
        count: messages.length - 1,
      });
    },
    validate: (node, ctx = {}) => {
      const inboxId = node.data.inbox_id;
      if (inboxId && referenceMissing(ctx.inboxes, inboxId)) {
        return [missingReference(node, 'inbox_id', 'inbox')];
      }
      const messages = node.data.messages || [];
      const incomplete = messages.some(message =>
        message.kind === 'attachment'
          ? !message.blob_id
          : isBlank(message.content)
      );
      if (!messages.length || incomplete) {
        return [fieldIssue(node, 'messages')];
      }
      return [];
    },
  },
  question: {
    category: 'messages',
    icon: 'i-lucide-message-circle-question',
    color: COLORS.blue,
    labelKey: 'FLOW_EDITOR.BLOCKS.QUESTION',
    form: 'QuestionForm',
    waits: 'reply',
    hasTarget: true,
    defaultData: () => ({
      name: '',
      content: '',
      target: { type: 'contact_name', key: null },
      validation: 'text',
      min_length: 2,
      no_reply_minutes: 30,
    }),
    outputs: () => [
      { handle: 'answered', labelKey: `${OUT}.ANSWERED` },
      { handle: 'invalid', labelKey: `${OUT}.INVALID` },
      noReplyOutput,
    ],
    summary: data => data.content || '',
    validate: node => {
      const { content, target } = node.data;
      const issues = [];
      if (isBlank(content)) issues.push(fieldIssue(node, 'content'));
      const needsKey = ['contact_attribute', 'conversation_attribute'].includes(
        target?.type
      );
      if (!target?.type || (needsKey && isBlank(target.key))) {
        issues.push(fieldIssue(node, 'target'));
      }
      return issues;
    },
  },
  menu: {
    category: 'messages',
    icon: 'i-lucide-list',
    color: COLORS.blue,
    labelKey: 'FLOW_EDITOR.BLOCKS.MENU',
    form: 'MenuForm',
    waits: 'reply',
    hasTarget: true,
    defaultData: t => ({
      name: '',
      content: '',
      options: [{ id: randomId(6), title: '', aliases: [] }],
      interactive_type: 'button',
      list_button_text: t('FLOW_EDITOR.DEFAULTS.MENU_LIST_BUTTON'),
      footer: t('FLOW_EDITOR.DEFAULTS.MENU_FOOTER'),
      save_to: null,
      no_reply_minutes: 30,
    }),
    outputs: data => [
      ...optionOutputs(data.options, `${OUT}.OPTION`),
      { handle: 'invalid', labelKey: `${OUT}.INVALID` },
      noReplyOutput,
    ],
    summary: data => data.content || '',
    validate: node => {
      const { content, options } = node.data;
      const issues = [];
      if (isBlank(content)) issues.push(fieldIssue(node, 'content'));
      if (!options?.length || options.some(option => isBlank(option.title))) {
        issues.push(fieldIssue(node, 'options'));
      }
      return issues;
    },
  },
  template: {
    category: 'messages',
    icon: 'i-lucide-file-text',
    color: COLORS.teal,
    labelKey: 'FLOW_EDITOR.BLOCKS.TEMPLATE',
    form: 'TemplateForm',
    // Without quick-reply buttons the template only sends and goes on.
    waits: data => (data.buttons?.length ? 'reply' : null),
    hasTarget: true,
    defaultData: () => ({
      name: '',
      inbox_id: null,
      template_name: '',
      language: '',
      category: '',
      body_text: '',
      params: {},
      buttons: [],
      no_reply_minutes: 720,
    }),
    outputs: data =>
      data.buttons?.length
        ? [
            ...optionOutputs(data.buttons, `${OUT}.BUTTON`),
            { handle: 'invalid', labelKey: `${OUT}.INVALID` },
            noReplyOutput,
          ]
        : [{ handle: 'out', labelKey: `${OUT}.NEXT` }],
    summary: data => data.template_name || '',
    validate: (node, ctx = {}) => {
      const { inbox_id: inboxId, template_name: templateName } = node.data;
      const issues = [];
      if (!inboxId) issues.push(fieldIssue(node, 'inbox_id'));
      else if (referenceMissing(ctx.inboxes, inboxId)) {
        issues.push(missingReference(node, 'inbox_id', 'inbox'));
      }
      if (isBlank(templateName)) issues.push(fieldIssue(node, 'template_name'));
      return issues;
    },
  },
  condition: {
    category: 'logic',
    icon: 'i-lucide-git-branch',
    color: COLORS.amber,
    labelKey: 'FLOW_EDITOR.BLOCKS.CONDITION',
    form: 'ConditionForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      branches: [{ id: randomId(6), name: '', rules: [] }],
    }),
    outputs: data => [
      ...(data.branches || []).map((branch, index) => ({
        handle: `branch_${branch.id}`,
        label: branch.name,
        labelKey: `${OUT}.BRANCH`,
        labelParams: { n: index + 1 },
      })),
      { handle: 'else', labelKey: `${OUT}.ELSE` },
    ],
    summary: (data, t) =>
      t('FLOW_EDITOR.SUMMARY.BRANCHES', {
        count: (data.branches || []).length,
      }),
    validate: node => {
      const branches = node.data.branches || [];
      const invalid = branches.some(
        branch =>
          !branch.rules?.length ||
          branch.rules.some(
            rule =>
              !rule.attribute_type ||
              !rule.operator ||
              (ruleNeedsValues(rule) && !rule.values?.length)
          )
      );
      if (!branches.length || invalid) return [fieldIssue(node, 'branches')];
      return [];
    },
  },
  schedule: {
    category: 'logic',
    icon: 'i-lucide-calendar-clock',
    color: COLORS.amber,
    labelKey: 'FLOW_EDITOR.BLOCKS.SCHEDULE',
    form: 'ScheduleForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      mode: 'ranges',
      ranges: [
        {
          id: randomId(6),
          name: '',
          days: [1, 2, 3, 4, 5],
          from: '08:00',
          to: '18:00',
        },
      ],
    }),
    outputs: data => {
      if (data.mode === 'inbox_hours') {
        return [
          { handle: 'open', labelKey: `${OUT}.OPEN` },
          { handle: 'closed', labelKey: `${OUT}.CLOSED` },
        ];
      }
      return [
        ...(data.ranges || []).map((range, index) => ({
          handle: `range_${range.id}`,
          label: range.name,
          labelKey: `${OUT}.RANGE`,
          labelParams: { n: index + 1 },
        })),
        { handle: 'default', labelKey: `${OUT}.OUTSIDE_RANGES` },
      ];
    },
    summary: (data, t) =>
      data.mode === 'inbox_hours'
        ? t('FLOW_EDITOR.SUMMARY.INBOX_HOURS')
        : t('FLOW_EDITOR.SUMMARY.RANGES', {
            count: (data.ranges || []).length,
          }),
    validate: node => {
      if (node.data.mode === 'inbox_hours') return [];
      const ranges = node.data.ranges || [];
      const invalid = ranges.some(
        range => !range.days?.length || !range.from || !range.to
      );
      if (!ranges.length || invalid) return [fieldIssue(node, 'ranges')];
      return [];
    },
  },
  wait: {
    category: 'logic',
    icon: 'i-lucide-hourglass',
    color: COLORS.amber,
    labelKey: 'FLOW_EDITOR.BLOCKS.WAIT',
    form: 'WaitForm',
    waits: 'time',
    hasTarget: true,
    defaultData: () => ({
      name: '',
      mode: 'duration',
      amount: 1,
      unit: 'hours',
      time: '09:00',
      weekdays_only: true,
    }),
    outputs: () => [
      { handle: 'timeout', labelKey: `${OUT}.TIMEOUT` },
      { handle: 'replied', labelKey: `${OUT}.REPLIED`, optional: true },
    ],
    summary: (data, t) => {
      if (data.mode === 'working_hours') {
        return t('FLOW_EDITOR.SUMMARY.WAIT_WORKING');
      }
      if (data.mode === 'until_time') {
        return t('FLOW_EDITOR.SUMMARY.WAIT_UNTIL', { time: data.time || '' });
      }
      return t('FLOW_EDITOR.SUMMARY.WAIT_DURATION', {
        amount: data.amount ?? '',
        unit: (WAIT_UNIT_LABELS[data.unit] || WAIT_UNIT_LABELS.minutes)(t),
      });
    },
    validate: node => {
      const { mode, amount, unit, time } = node.data;
      if (mode === 'until_time') {
        return isBlank(time) ? [fieldIssue(node, 'time')] : [];
      }
      if (mode !== 'duration') return [];
      if (!(Number(amount) > 0)) return [fieldIssue(node, 'amount')];
      const minutes = Number(amount) * (WAIT_UNIT_MINUTES[unit] || 1);
      if (minutes > MAX_WAIT_MINUTES) {
        return [fieldIssue(node, 'amount', 'wait_too_long')];
      }
      return [];
    },
  },
  // Runs another published flow for the same contact and waits for it to end.
  subflow: {
    category: 'logic',
    icon: 'i-lucide-workflow',
    color: COLORS.amber,
    labelKey: 'FLOW_EDITOR.BLOCKS.SUBFLOW',
    form: 'SubflowForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({ name: '', flow_id: null }),
    outputs: () => [
      { handle: 'done', labelKey: `${OUT}.SUBFLOW_DONE` },
      { handle: 'failed', labelKey: `${OUT}.SUBFLOW_FAILED` },
    ],
    summary: (data, t, ctx = {}) => {
      const called = (ctx.flows || []).find(item => item.id === data.flow_id);
      return called
        ? t('FLOW_EDITOR.SUMMARY.SUBFLOW', { name: called.name })
        : '';
    },
    validate: (node, ctx = {}) => {
      const flowId = node.data.flow_id;
      if (!flowId) return [fieldIssue(node, 'flow_id')];
      if (flowId === ctx.flow?.id || referenceMissing(ctx.flows, flowId)) {
        return [missingReference(node, 'flow_id', 'flow')];
      }
      return [];
    },
  },
  crm_action: {
    category: 'actions',
    icon: 'i-lucide-zap',
    color: COLORS.iris,
    labelKey: 'FLOW_EDITOR.BLOCKS.CRM_ACTION',
    form: 'CrmActionForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({ name: '', actions: [] }),
    outputs: () => [{ handle: 'out', labelKey: `${OUT}.NEXT` }],
    summary: (data, t) =>
      (data.actions || []).map(action => actionLabel(action, t)).join(' · '),
    validate: node => {
      const actions = node.data.actions || [];
      const automationActions = actions.filter(
        action => !isFlowAttributeAction(action)
      );
      const incomplete =
        actions.some(action => !action.action_name) ||
        actions.some(
          action =>
            isFlowAttributeAction(action) && !action.action_params?.[0]?.key
        ) ||
        actions.some(isPrivateMessageBlank) ||
        Object.keys(validateActions(automationActions)).some(key =>
          key.startsWith('action_')
        );
      if (!actions.length || incomplete) return [fieldIssue(node, 'actions')];
      return [];
    },
  },
  webhook: {
    category: 'actions',
    icon: 'i-lucide-webhook',
    color: COLORS.iris,
    labelKey: 'FLOW_EDITOR.BLOCKS.WEBHOOK',
    form: 'WebhookForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      method: 'POST',
      url: '',
      headers: [],
      body: '',
      save: [],
    }),
    outputs: () => [
      { handle: 'success', labelKey: `${OUT}.SUCCESS` },
      { handle: 'failure', labelKey: `${OUT}.FAILURE` },
    ],
    summary: data => (data.url ? `${data.method} ${data.url}` : ''),
    validate: node => {
      const { url } = node.data;
      if (isBlank(url)) return [fieldIssue(node, 'url')];
      if (!isValidWebhookUrl(url)) {
        return [fieldIssue(node, 'url', 'invalid_url')];
      }
      return [];
    },
  },
  // Loads Públicos for a run without contact ("Uma execução só"), for the Webhook to send.
  audience: {
    category: 'actions',
    icon: 'i-lucide-users',
    color: COLORS.violet,
    labelKey: 'FLOW_EDITOR.BLOCKS.AUDIENCE',
    form: 'AudienceForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({ name: '', audience_ids: [], dedupe: true }),
    outputs: () => [
      { handle: 'out', labelKey: `${OUT}.NEXT` },
      { handle: 'empty', labelKey: `${OUT}.AUDIENCE_EMPTY`, optional: true },
    ],
    summary: (data, t) =>
      t('FLOW_EDITOR.SUMMARY.AUDIENCES', {
        count: (data.audience_ids || []).length,
      }),
    validate: node =>
      (node.data.audience_ids || []).length
        ? []
        : [fieldIssue(node, 'audience_ids')],
  },
  secretary: {
    category: 'attendance',
    icon: 'i-lucide-sparkles',
    color: COLORS.violet,
    labelKey: 'FLOW_EDITOR.BLOCKS.SECRETARY',
    form: 'SecretaryForm',
    waits: 'secretary',
    hasTarget: true,
    defaultData: () => ({ name: '', message: '', note: '' }),
    outputs: () => [
      {
        handle: 'transferred',
        labelKey: `${OUT}.SECRETARY_TRANSFERRED`,
        optional: true,
        hintKey: `${OUT}.SECRETARY_TRANSFERRED_HINT`,
      },
    ],
    summary: (_data, t) => t('FLOW_EDITOR.SUMMARY.SECRETARY'),
    validate: () => [],
  },
  transfer: {
    category: 'end',
    icon: 'i-lucide-users',
    color: COLORS.ruby,
    labelKey: 'FLOW_EDITOR.BLOCKS.TRANSFER',
    form: 'TransferForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      team_id: null,
      agent_id: null,
      message: '',
      note: '',
    }),
    outputs: () => [],
    summary: (data, _t, ctx = {}) => {
      const team = (ctx.teams || []).find(item => item.id === data.team_id);
      const agent = (ctx.agents || []).find(item => item.id === data.agent_id);
      return [team?.name, agent?.name].filter(Boolean).join(' · ');
    },
    validate: (node, ctx = {}) => {
      const { team_id: teamId, agent_id: agentId } = node.data;
      if (!teamId && !agentId) return [fieldIssue(node, 'team_id')];
      const issues = [];
      if (teamId && referenceMissing(ctx.teams, teamId)) {
        issues.push(missingReference(node, 'team_id', 'team'));
      }
      if (agentId && referenceMissing(ctx.agents, agentId)) {
        issues.push(missingReference(node, 'agent_id', 'agent'));
      }
      return issues;
    },
  },
  end: {
    category: 'end',
    icon: 'i-lucide-circle-stop',
    color: COLORS.slate,
    labelKey: 'FLOW_EDITOR.BLOCKS.END',
    form: 'EndForm',
    waits: null,
    hasTarget: true,
    defaultData: () => ({
      name: '',
      message: '',
      resolve: false,
      error: false,
      error_message: '',
    }),
    outputs: () => [],
    summary: (data, t) => {
      if (data.error) {
        return t('FLOW_EDITOR.SUMMARY.END_ERROR', {
          reason: data.error_message || '',
        });
      }
      return data.message || t('FLOW_EDITOR.SUMMARY.END');
    },
    validate: () => [],
  },
  // A note on the canvas to organize the flow: never connected, never run.
  sticky: {
    category: 'note',
    icon: 'i-lucide-sticky-note',
    color: COLORS.amber,
    labelKey: 'FLOW_EDITOR.BLOCKS.STICKY',
    form: null,
    waits: null,
    hasTarget: false,
    defaultData: t => ({
      content: t('FLOW_EDITOR.STICKY.DEFAULT'),
      color: 'amber',
      width: STICKY_SIZE.width,
      height: STICKY_SIZE.height,
    }),
    outputs: () => [],
    summary: () => '',
    validate: () => [],
  },
};

export const getBlockType = type => BLOCK_TYPES[type];

export const isFixedNode = node => FIXED_NODE_IDS.includes(node?.type);

export const isNote = node => node?.type === 'sticky';

export const waitsFor = node => {
  const waits = BLOCK_TYPES[node.type]?.waits;
  return typeof waits === 'function' ? waits(node.data || {}) : waits;
};

export const outputsFor = node =>
  BLOCK_TYPES[node.type]?.outputs(node.data || {}) || [];

export const paletteTypes = () =>
  Object.entries(BLOCK_TYPES)
    .filter(([, block]) => !['fixed', 'note'].includes(block.category))
    .map(([type, block]) => ({ type, ...block }));
