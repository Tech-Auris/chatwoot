import { AUTOMATION_RULE_EVENTS } from '../automation/constants';

const MESSAGE_TRIGGERS = ['conversation_started', 'keyword'];
const WEEK_ORDER = [1, 2, 3, 4, 5, 6, 0];

// "2 h", "30 min", "3 d": the wait of an "Evento" trigger, kept in minutes.
const durationText = (minutes, t) => {
  if (minutes % 1440 === 0) {
    return t('FLOWS.TRIGGER_SUMMARY.DURATION.DAYS', { n: minutes / 1440 });
  }
  if (minutes % 60 === 0) {
    return t('FLOWS.TRIGGER_SUMMARY.DURATION.HOURS', { n: minutes / 60 });
  }
  return t('FLOWS.TRIGGER_SUMMARY.DURATION.MINUTES', { n: minutes });
};

// "Evento: Conversa criada · espera 2 h"
const eventSummary = (event, t) => {
  if (!event) return t('FLOWS.TRIGGER_SUMMARY.EVENT', { event: '' });
  const definition = AUTOMATION_RULE_EVENTS.find(
    item => item.key === event.event_name
  );
  const name = definition
    ? t(`AUTOMATION.EVENTS.${definition.value}`)
    : event.event_name || '';
  const base = t('FLOWS.TRIGGER_SUMMARY.EVENT', { event: name });
  if (!event.execution_delay) return base;

  let waitKey = 'EVENT_WAIT';
  if (event.event_name === 'appointment_upcoming') waitKey = 'EVENT_BEFORE';
  else if (event.execution_delay_trigger === 'inactivity') {
    waitKey = 'EVENT_INACTIVE';
  }
  const duration = durationText(event.execution_delay, t);
  return `${base} · ${t(`FLOWS.TRIGGER_SUMMARY.${waitKey}`, { duration })}`;
};

// "Agendado: Seg, Ter, Qua às 09:00"
const scheduleSummary = (schedule, t) => {
  const days = WEEK_ORDER.filter(day => (schedule?.days || []).includes(day))
    .map(day => t(`FLOW_BLOCKS.SCHEDULE.DAYS.D${day}`))
    .join(', ');
  return t('FLOWS.TRIGGER_SUMMARY.SCHEDULED', {
    days,
    time: schedule?.time || '',
  });
};

// Short description of when a flow starts, for the "Gatilho" column and the Início block.
export const triggerSummary = (trigger, t) => {
  const type = trigger?.type;
  if (!type) return t('FLOWS.TRIGGER_SUMMARY.NONE');

  if (type === 'keyword') {
    const keywords = (trigger.keywords || []).join(', ');
    return t('FLOWS.TRIGGER_SUMMARY.KEYWORD', { keywords });
  }

  if (type === 'conversation_started') {
    const base = t('FLOWS.TRIGGER_SUMMARY.CONVERSATION_STARTED');
    if (trigger.audience === 'new') {
      return `${base} · ${t('FLOWS.TRIGGER_SUMMARY.AUDIENCE_NEW')}`;
    }
    if (trigger.audience === 'returning') {
      return `${base} · ${t('FLOWS.TRIGGER_SUMMARY.AUDIENCE_RETURNING')}`;
    }
    return base;
  }

  if (type === 'event') return eventSummary(trigger.event, t);

  if (type === 'pipeline_stage') {
    const count = (trigger.pipeline_stage_ids || []).length;
    return t('FLOWS.TRIGGER_SUMMARY.PIPELINE_STAGE', { count }, count);
  }

  if (type === 'scheduled') return scheduleSummary(trigger.schedule, t);

  if (type === 'webhook') return t('FLOWS.TRIGGER_SUMMARY.WEBHOOK');

  return t('FLOWS.TRIGGER_SUMMARY.MANUAL');
};

// The "Caixas" column, for the triggers started by a patient's message. The Secretária scope
// follows the Super Admin, so it is named, not listed; no inbox chosen means any inbox.
export const inboxSummary = (trigger, inboxes, t) => {
  if (!MESSAGE_TRIGGERS.includes(trigger?.type)) return '—';
  if (trigger.inbox_scope === 'secretary') {
    return t('FLOWS.INBOX_SUMMARY.SECRETARY');
  }

  const names = (trigger.inbox_ids || [])
    .map(id => inboxes.find(inbox => inbox.id === id)?.name)
    .filter(Boolean);
  return names.length ? names.join(', ') : t('FLOWS.INBOX_SUMMARY.ANY');
};

export const totalExecutions = flow =>
  (flow.executions_in_progress_count || 0) +
  (flow.executions_with_secretary_count || 0);

// The sort options of the Fluxos screen (like n8n's), also used for folders.
export const SORTS = ['updated', 'created', 'name', 'name_desc'];
const COMPARE = {
  updated: (a, b) => (b.updated_at || 0) - (a.updated_at || 0),
  created: (a, b) => (b.created_at || 0) - (a.created_at || 0),
  name: (a, b) => a.name.localeCompare(b.name),
  name_desc: (a, b) => b.name.localeCompare(a.name),
};

export const sortFlows = (flows, sortBy) =>
  [...flows].sort(COMPARE[sortBy] || COMPARE.updated);

// A flow passes the tags filter when it has any of the chosen tags.
// Archived flows only show with "Mostrar fluxos arquivados" (like n8n).
export const filterFlows = (
  flows,
  { query, status, tags = [], archived = false }
) => {
  const normalizedQuery = (query || '').trim().toLowerCase();
  return flows.filter(flow => {
    if (flow.archived_at && !archived) return false;
    if (status && flow.status !== status) return false;
    if (tags.length && !tags.some(tag => (flow.tags || []).includes(tag))) {
      return false;
    }
    if (!normalizedQuery) return true;
    return flow.name.toLowerCase().includes(normalizedQuery);
  });
};

export const allTags = flows =>
  [...new Set(flows.flatMap(flow => flow.tags || []))].sort((a, b) =>
    a.localeCompare(b)
  );

// The folders from the root down to `folderId` (the breadcrumb).
export const folderPath = (folders, folderId) => {
  const byId = new Map(folders.map(folder => [folder.id, folder]));
  const path = [];
  let folder = byId.get(folderId);
  while (folder && !path.includes(folder)) {
    path.unshift(folder);
    folder = byId.get(folder.parent_id);
  }
  return path;
};

// Every folder as "Marketing / Campanhas", for the "Mover para pasta" picker.
export const folderOptions = folders =>
  folders
    .map(folder => ({
      value: folder.id,
      label: folderPath(folders, folder.id)
        .map(item => item.name)
        .join(' / '),
    }))
    .sort((a, b) => a.label.localeCompare(b.label));

// Flows and subfolders directly inside a folder (null is the root).
export const folderContents = (folders, flows, folderId) => ({
  folders: folders.filter(folder => (folder.parent_id ?? null) === folderId),
  flows: flows.filter(flow => (flow.folder_id ?? null) === folderId),
});

export const downloadJsonFile = (fileName, content) => {
  const blob = new Blob([JSON.stringify(content, null, 2)], {
    type: 'application/json',
  });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.setAttribute('download', fileName);
  link.setAttribute('href', url);
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 0);
};
