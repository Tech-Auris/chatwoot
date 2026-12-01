import { shortId } from './useNodeForm';

// Defaults of each block's `data`, `flow.trigger` and `flow.settings`, as in
// tmp/flow-builder-contract.md (v2). `t` gives the default texts in the account's
// language.

export const MAX_BALLOONS = 5;
export const MAX_MENU_OPTIONS = 10;
export const MAX_BUTTON_OPTIONS = 3;
export const BUTTON_TITLE_MAX = 20;
export const LIST_TITLE_MAX = 24;
export const LIST_BUTTON_TEXT_MAX = 20;
export const MAX_BRANCHES = 5;
export const MAX_DELAY_SECONDS = 60;
export const MAX_WAIT_MINUTES = 30 * 24 * 60;
export const MAX_ATTACHMENT_BYTES = 16 * 1024 * 1024;
export const SECRET_MASK = '••••';

export const newBalloon = (kind = 'text') => ({
  id: shortId(),
  kind,
  content: '',
  blob_id: null,
  filename: null,
  file_type: null,
  delay_seconds: 0,
});

export const newMenuOption = (title = '') => ({
  id: shortId(),
  title,
  aliases: [],
});

export const newRule = () => ({
  attribute_type: '',
  attribute_key: '',
  operator: 'equal_to',
  values: [],
});

export const newBranch = name => ({
  id: shortId(),
  name,
  rules: [newRule()],
});

export const newRange = name => ({
  id: shortId(),
  name,
  days: [1, 2, 3, 4, 5],
  from: '08:00',
  to: '18:00',
});

export const triggerDefaults = () => ({
  type: 'manual',
  inbox_scope: 'selected',
  inbox_ids: [],
  audience: 'all',
  exclude: {
    label_ids: [],
    funnel_stage_ids: [],
    pipeline_stage_ids: [],
    human_assigned: false,
  },
  keywords: [],
  keyword_match: 'contains',
  keyword_scope: 'first_message',
  cooldown_minutes: null,
  run_mode: 'per_contact',
  event: {
    event_name: 'conversation_created',
    conditions: [],
    execution_delay: null,
    execution_delay_trigger: null,
  },
  schedule: {
    time: '09:00',
    days: [1, 2, 3, 4, 5],
    label_ids: [],
    funnel_stage_ids: [],
    pipeline_stage_ids: [],
  },
  pipeline_stage_ids: [],
});

export const settingsDefaults = t => ({
  invalid_reply_message: t('FLOW_BLOCKS.DEFAULTS.INVALID_REPLY_MESSAGE'),
  max_attempts: 3,
  no_reply: {
    reminder_minutes: null,
    reminder_message: t('FLOW_BLOCKS.DEFAULTS.REMINDER_MESSAGE'),
    timeout_minutes: 30,
    fallback: { type: 'end', team_id: null },
  },
  stop_keywords: [],
  stop_action: { type: 'end', team_id: null },
  restart_keywords: [],
  default_inbox_id: null,
});

export const messageDefaults = () => ({
  inbox_id: null,
  messages: [newBalloon()],
});

export const questionDefaults = () => ({
  content: '',
  target: { type: 'contact_name', key: null },
  validation: 'text',
  min_length: 2,
  no_reply_minutes: 30,
});

export const menuDefaults = t => ({
  content: '',
  options: [newMenuOption()],
  interactive_type: 'button',
  list_button_text: t('FLOW_BLOCKS.DEFAULTS.LIST_BUTTON_TEXT'),
  footer: t('FLOW_BLOCKS.DEFAULTS.MENU_FOOTER'),
  save_to: null,
  no_reply_minutes: 30,
});

export const templateDefaults = () => ({
  inbox_id: null,
  template_name: '',
  language: '',
  category: '',
  body_text: '',
  params: {},
  buttons: [],
  no_reply_minutes: 720,
});

export const conditionDefaults = t => ({
  branches: [newBranch(t('FLOW_BLOCKS.CONDITION.BRANCH_DEFAULT_NAME'))],
});

export const scheduleDefaults = t => ({
  mode: 'ranges',
  ranges: [newRange(t('FLOW_BLOCKS.SCHEDULE.RANGE_DEFAULT_NAME'))],
});

export const waitDefaults = () => ({
  mode: 'duration',
  amount: 2,
  unit: 'hours',
  time: '09:00',
  weekdays_only: true,
});

export const crmActionDefaults = () => ({ actions: [] });

export const webhookDefaults = () => ({
  method: 'POST',
  url: '',
  headers: [],
  body: '',
  save: [],
});

export const secretaryDefaults = () => ({ message: '', note: '' });

export const transferDefaults = () => ({
  team_id: null,
  agent_id: null,
  message: '',
  note: '',
});

export const endDefaults = () => ({
  message: '',
  resolve: false,
  error: false,
  error_message: '',
});
