// Short description of when a flow starts, for the "Gatilho" column.
export const triggerSummary = (trigger, t) => {
  const type = trigger?.type || 'manual';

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

  return t('FLOWS.TRIGGER_SUMMARY.MANUAL');
};

// The "Caixas" column: the Secretária scope follows the Super Admin, so it is named, not listed.
export const inboxSummary = (trigger, inboxes, t) => {
  if (!trigger || trigger.type === 'manual') return '—';
  if (trigger.inbox_scope === 'secretary') {
    return t('FLOWS.INBOX_SUMMARY.SECRETARY');
  }

  const names = (trigger.inbox_ids || [])
    .map(id => inboxes.find(inbox => inbox.id === id)?.name)
    .filter(Boolean);
  return names.length ? names.join(', ') : t('FLOWS.INBOX_SUMMARY.NONE');
};

export const executionsSummary = (flow, t) => {
  const inFlow = flow.executions_in_progress_count || 0;
  const withSecretary = flow.executions_with_secretary_count || 0;
  if (!withSecretary) return String(inFlow);
  return `${inFlow} · ${t('FLOWS.EXECUTIONS.WITH_SECRETARY', { count: withSecretary })}`;
};

export const totalExecutions = flow =>
  (flow.executions_in_progress_count || 0) +
  (flow.executions_with_secretary_count || 0);

// The system flow always leads; the rest follow the chosen order.
export const sortFlows = (flows, sortBy) => {
  const compare =
    sortBy === 'name'
      ? (a, b) => a.name.localeCompare(b.name)
      : (a, b) => (b.updated_at || 0) - (a.updated_at || 0);

  return [...flows].sort((a, b) => {
    const systemOrder =
      Number(Boolean(b.system_key)) - Number(Boolean(a.system_key));
    return systemOrder || compare(a, b);
  });
};

export const filterFlows = (flows, { query, status }) => {
  const normalizedQuery = (query || '').trim().toLowerCase();
  return flows.filter(flow => {
    if (status && flow.status !== status) return false;
    if (!normalizedQuery) return true;
    return flow.name.toLowerCase().includes(normalizedQuery);
  });
};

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
