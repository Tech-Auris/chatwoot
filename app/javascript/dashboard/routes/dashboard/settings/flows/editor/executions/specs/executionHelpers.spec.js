import {
  EMPTY_FILTERS,
  activeFilterCount,
  buildExecutionParams,
  executionDuration,
  executionNodeStates,
  formatExecutionDuration,
  statusLabel,
} from '../executionHelpers';

const t = (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key);
const isFailed = event => event.kind === 'crm_action_failed';

describe('buildExecutionParams', () => {
  it('leaves empty filters out', () => {
    expect(buildExecutionParams(EMPTY_FILTERS)).toEqual({ page: 1 });
  });

  it('sends the status and the start range as unix seconds', () => {
    const filters = {
      status: 'failed',
      startedFrom: '2026-11-30T09:00',
      startedTo: '2026-11-30T18:30',
    };
    expect(buildExecutionParams(filters, 2)).toEqual({
      page: 2,
      status: 'failed',
      started_from: new Date('2026-11-30T09:00').getTime() / 1000,
      started_to: new Date('2026-11-30T18:30').getTime() / 1000,
    });
    expect(activeFilterCount(filters)).toBe(3);
    expect(activeFilterCount(EMPTY_FILTERS)).toBe(0);
  });
});

describe('durations', () => {
  it('uses the largest units', () => {
    expect(formatExecutionDuration(t, 42)).toContain('SECONDS {"seconds":42}');
    expect(formatExecutionDuration(t, 125)).toContain(
      'MINUTES {"minutes":2,"seconds":5}'
    );
    expect(formatExecutionDuration(t, 7380)).toContain(
      'HOURS {"hours":2,"minutes":3}'
    );
    expect(formatExecutionDuration(t, 90000)).toContain(
      'DAYS {"days":1,"hours":1}'
    );
  });

  it('reads "in progress" while the run has not ended', () => {
    expect(executionDuration(t, { started_at: 100, ended_at: null })).toBe(
      'FLOW_EDITOR.EXECUTIONS.IN_PROGRESS'
    );
  });
});

describe('statusLabel', () => {
  it('translates known statuses and keeps unknown ones', () => {
    expect(statusLabel(t, 'running')).toBe(
      'FLOW_EDITOR.EXECUTIONS.STATUS.RUNNING'
    );
    expect(statusLabel(t, 'other')).toBe('other');
  });
});

describe('executionNodeStates', () => {
  const events = [
    { kind: 'started', node_id: null },
    { kind: 'node_entered', node_id: 'n_menu' },
    { kind: 'crm_action_failed', node_id: 'n_crm' },
    { kind: 'node_entered', node_id: 'n_wait' },
  ];

  it('marks the path, the failures and the current block', () => {
    const states = executionNodeStates(
      { status: 'waiting', current_node: { id: 'n_wait' } },
      events,
      isFailed
    );
    expect([...states.visited]).toEqual(['n_menu', 'n_crm', 'n_wait', 'start']);
    expect([...states.failed]).toEqual(['n_crm']);
    expect(states.current).toBe('n_wait');
  });

  it('marks the last block of a failed run as broken', () => {
    const states = executionNodeStates(
      { status: 'failed', current_node: null },
      events,
      isFailed
    );
    expect(states.current).toBeNull();
    expect([...states.failed]).toEqual(['n_crm', 'n_wait']);
  });
});
