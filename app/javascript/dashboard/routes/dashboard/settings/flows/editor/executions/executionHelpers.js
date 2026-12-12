// Keyed by the API enum, in the order of the status filter.
export const EXECUTION_STATUSES = {
  failed: {
    icon: 'i-lucide-circle-x',
    text: 'text-n-ruby-11',
    border: 'border-s-n-ruby-9',
  },
  stopped: {
    icon: 'i-lucide-circle-slash',
    text: 'text-n-slate-11',
    border: 'border-s-n-slate-8',
  },
  running: {
    icon: 'i-lucide-clock',
    text: 'text-n-slate-11',
    border: 'border-s-n-blue-7',
  },
  executing: {
    icon: 'i-lucide-loader-circle animate-spin',
    text: 'text-n-blue-11',
    border: 'border-s-n-blue-9',
  },
  completed: {
    icon: 'i-lucide-circle-check',
    text: 'text-n-teal-11',
    border: 'border-s-n-teal-9',
  },
  waiting: {
    icon: 'i-lucide-hourglass',
    text: 'text-n-amber-11',
    border: 'border-s-n-amber-9',
  },
};

export const statusLabel = (t, status) =>
  EXECUTION_STATUSES[status]
    ? t(`FLOW_EDITOR.EXECUTIONS.STATUS.${status.toUpperCase()}`)
    : status;

export const statusStyle = status =>
  EXECUTION_STATUSES[status] || EXECUTION_STATUSES.stopped;

export const isUnfinished = execution =>
  ['running', 'waiting', 'executing'].includes(execution?.status);

export const EMPTY_FILTERS = { status: '', startedFrom: '', startedTo: '' };

// `datetime-local` value ("2026-11-30T09:57") in the browser's time zone → unix seconds.
const toUnix = value => Math.floor(new Date(value).getTime() / 1000);

export const activeFilterCount = filters =>
  Object.keys(EMPTY_FILTERS).filter(key => filters[key]).length;

// Query params of the executions list; empty filters are left out ("any").
export const buildExecutionParams = (filters, page = 1) => {
  const params = { page };
  if (filters.status) params.status = filters.status;
  if (filters.startedFrom) params.started_from = toUnix(filters.startedFrom);
  if (filters.startedTo) params.started_to = toUnix(filters.startedTo);
  return params;
};

export const formatExecutionDuration = (t, totalSeconds) => {
  const seconds = Math.max(0, Math.round(totalSeconds));
  const days = Math.floor(seconds / 86400);
  const hours = Math.floor((seconds % 86400) / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const rest = seconds % 60;
  if (days) {
    return t('FLOW_EDITOR.EXECUTIONS.DURATION_UNITS.DAYS', { days, hours });
  }
  if (hours) {
    return t('FLOW_EDITOR.EXECUTIONS.DURATION_UNITS.HOURS', { hours, minutes });
  }
  if (minutes) {
    return t('FLOW_EDITOR.EXECUTIONS.DURATION_UNITS.MINUTES', {
      minutes,
      seconds: rest,
    });
  }
  return t('FLOW_EDITOR.EXECUTIONS.DURATION_UNITS.SECONDS', { seconds: rest });
};

export const executionDuration = (t, execution) =>
  execution.ended_at
    ? formatExecutionDuration(t, execution.ended_at - execution.started_at)
    : t('FLOW_EDITOR.EXECUTIONS.IN_PROGRESS');

// Which blocks of the graph the run went through, where it stands and where it broke.
export const executionNodeStates = (execution, events, isFailedEvent) => {
  const visited = new Set(events.map(event => event.node_id).filter(Boolean));
  // The Início has no event of its own: every run goes through it.
  if (events.length) visited.add('start');
  const failed = new Set(
    events
      .filter(event => event.node_id && isFailedEvent(event))
      .map(event => event.node_id)
  );
  const current = isUnfinished(execution)
    ? execution.current_node?.id || null
    : null;
  if (current) visited.add(current);
  if (execution.status === 'failed') {
    const lastNodeId = events.findLast(event => event.node_id)?.node_id;
    if (lastNodeId) failed.add(lastNodeId);
  }
  return { visited, failed, current };
};
