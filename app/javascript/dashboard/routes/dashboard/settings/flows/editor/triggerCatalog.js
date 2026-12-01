// The flow's gatilhos as n8n-like blocks: groups (Atendimento, Funil e pipeline, Agenda…) each
// with its events. A flow has one gatilho, on the Início: picking one in the "+" sets the
// Início's trigger, and the Início shows it as "<group> → <event>". Groups marked `soon` are
// the systems that will plug in later (Gestão, Clínica Virtual).
const event = eventName => ({ type: 'event', event_name: eventName });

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

const matches = (item, trigger) =>
  item.trigger.type === trigger?.type &&
  (item.trigger.type !== 'event' ||
    item.trigger.event_name === trigger?.event?.event_name);

// The group and item a flow's trigger belongs to (Atendimento → Conversa criada).
export const triggerEntry = trigger => {
  const group = TRIGGER_GROUPS.find(item =>
    item.items.some(entry => matches(entry, trigger))
  );
  return group
    ? { group, item: group.items.find(entry => matches(entry, trigger)) }
    : null;
};

// The flow trigger after picking an item: the type changes, an event keeps its other settings.
export const applyTriggerItem = (current, item) => {
  const next = { ...(current || {}), type: item.trigger.type };
  if (item.trigger.type === 'event') {
    next.event = {
      ...(current?.event || {}),
      event_name: item.trigger.event_name,
    };
  }
  return next;
};
