// The flow's gatilhos as n8n-like blocks: groups (Atendimento, Funil e pipeline, Agenda…) each
// with its events. A flow has one gatilho, on the Início: picking one in the "+" sets the
// Início's trigger, and the Início shows it as "<group> → <event>"; each one opens its own
// settings. Groups marked `soon` are the systems that will plug in later (Gestão, Clínica Virtual).
//
// `wait` items are the Automations' waits ("Cliente não respondeu"…): an event that only fires
// once the time passed with nothing changing (the account needs the delayed automations).
const event = eventName => ({ type: 'event', event_name: eventName });
const wait = (key, eventName) => ({
  key,
  wait: key,
  requires: 'delayed',
  trigger: event(eventName),
});

export const TRIGGER_GROUPS = [
  {
    key: 'attendance',
    icon: 'i-lucide-message-circle',
    items: [
      {
        key: 'conversation_started',
        trigger: { type: 'conversation_started' },
      },
      { key: 'keyword', trigger: { type: 'keyword' } },
      { key: 'conversation_created', trigger: event('conversation_created') },
      { key: 'message_created', trigger: event('message_created') },
      { key: 'message_edited', trigger: event('message_edited') },
      { key: 'conversation_updated', trigger: event('conversation_updated') },
      { key: 'conversation_opened', trigger: event('conversation_opened') },
      { key: 'conversation_resolved', trigger: event('conversation_resolved') },
      wait('customer_unresponsive', 'message_created'),
      wait('agent_unresponsive', 'message_created'),
      wait('conversation_inactive', 'conversation_updated'),
      wait('conversation_status', 'conversation_updated'),
    ],
  },
  {
    key: 'pipeline',
    icon: 'i-lucide-kanban',
    items: [
      { key: 'funnel_updated', trigger: event('funnel_updated') },
      { key: 'pipeline_stage', trigger: { type: 'pipeline_stage' } },
    ],
  },
  {
    key: 'agenda',
    icon: 'i-lucide-calendar-days',
    items: [
      { key: 'appointment_upcoming', trigger: event('appointment_upcoming') },
    ],
  },
  {
    key: 'schedule',
    icon: 'i-lucide-calendar-clock',
    items: [{ key: 'scheduled', trigger: { type: 'scheduled' } }],
  },
  {
    key: 'integrations',
    icon: 'i-lucide-webhook',
    items: [
      { key: 'webhook', trigger: { type: 'webhook' } },
      { key: 'manual', trigger: { type: 'manual' } },
    ],
  },
  { key: 'erp', icon: 'i-lucide-clipboard-list', soon: true, items: [] },
  { key: 'virtual_clinic', icon: 'i-lucide-building-2', soon: true, items: [] },
];

const firstValue = condition => {
  const value = condition?.values?.[0];
  return value && typeof value === 'object' ? value.id : value;
};

// Which wait an event trigger is, also for one saved before the `wait` key (a migrated rule):
// the same reading as the Automations' wait editor.
export const waitKey = trigger => {
  if (trigger?.type !== 'event') return null;
  if (trigger.wait) return trigger.wait;
  const rule = trigger.event || {};
  if (!rule.execution_delay || rule.event_name === 'appointment_upcoming') {
    return null;
  }
  if (rule.execution_delay_trigger === 'inactivity') {
    return 'conversation_inactive';
  }
  if (rule.event_name === 'conversation_updated') return 'conversation_status';
  const messageType = (rule.conditions || []).find(
    condition => condition.attribute_key === 'message_type'
  );
  return firstValue(messageType) === 'incoming'
    ? 'agent_unresponsive'
    : 'customer_unresponsive';
};

const matches = (item, trigger) => {
  if (item.trigger.type !== trigger?.type) return false;
  if (item.trigger.type !== 'event') return true;
  return (
    item.trigger.event_name === trigger.event?.event_name &&
    (item.wait || null) === waitKey(trigger)
  );
};

// The group and item a flow's trigger belongs to (Atendimento → Conversa criada).
export const triggerEntry = trigger => {
  const group = TRIGGER_GROUPS.find(item =>
    item.items.some(entry => matches(entry, trigger))
  );
  return group
    ? { group, item: group.items.find(entry => matches(entry, trigger)) }
    : null;
};

// The flow trigger after picking an item: the type changes; an event starts over with no
// conditions (another event's conditions don't apply), unless it is the same one again.
export const applyTriggerItem = (current, item) => {
  const { wait: _wait, ...rest } = current || {};
  const next = { ...rest, type: item.trigger.type };
  if (item.trigger.type !== 'event') return next;

  const same = triggerEntry(current)?.item.key === item.key;
  next.event = same
    ? current.event
    : {
        event_name: item.trigger.event_name,
        conditions: [],
        execution_delay: null,
        execution_delay_trigger: null,
      };
  if (item.wait) next.wait = item.wait;
  return next;
};
