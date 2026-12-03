import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsAPI from 'dashboard/api/flows';
import FlowExecutions from '../FlowExecutions.vue';
import ExecutionFilters from '../ExecutionFilters.vue';

vi.mock('dashboard/api/flows', () => ({
  default: {
    getExecutions: vi.fn(),
    getExecution: vi.fn(),
    stopExecution: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const row = (id, overrides = {}) => ({
  id,
  flow_id: 7,
  flow_version_number: 3,
  test: false,
  status: 'completed',
  started_at: 1764500000 - id,
  ended_at: 1764500000 - id + 65,
  started_by: 'trigger',
  contact: { id: 1, name: `Contato ${id}` },
  conversation_display_id: 40 + id,
  ...overrides,
});

const page = (payload, hasMore = false) => ({
  data: { payload, meta: { page: 1, has_more: hasMore } },
});

const ExecutionDetailStub = {
  name: 'ExecutionDetail',
  props: ['execution', 'isStopping'],
  emits: ['stop'],
  template: '<div data-test="detail">{{ execution.id }}</div>',
};

const mountList = () =>
  mount(FlowExecutions, {
    props: { flowId: 7 },
    global: {
      // The filter popover teleports with the account's text direction.
      plugins: [createStore({})],
      stubs: { ExecutionDetail: ExecutionDetailStub },
    },
  });

describe('FlowExecutions', () => {
  beforeEach(() => {
    FlowsAPI.getExecution.mockImplementation((_, id) =>
      Promise.resolve({ data: { ...row(id), events: [], graph: null } })
    );
  });

  it('lists the runs and selects the newest one', async () => {
    FlowsAPI.getExecutions.mockResolvedValue(
      page([
        row(2, { test: true }),
        row(1, { status: 'waiting', ended_at: null }),
      ])
    );
    const wrapper = mountList();
    await flushPromises();

    expect(FlowsAPI.getExecutions).toHaveBeenCalledWith(7, { page: 1 });
    const rows = wrapper.findAll('[data-test="execution-row"]');
    expect(rows).toHaveLength(2);
    expect(rows[0].text()).toContain('Success');
    expect(rows[0].text()).toContain('Test');
    expect(rows[0].text()).toContain('v3');
    expect(rows[0].text()).toContain('1min 5s');
    expect(rows[0].text()).toContain('Contato 2');
    expect(rows[0].text()).toContain('#42');
    expect(rows[1].text()).toContain('Waiting');
    expect(rows[1].text()).toContain('in progress');
    expect(FlowsAPI.getExecution).toHaveBeenCalledWith(7, 2);
    expect(wrapper.find('[data-test="detail"]').text()).toBe('2');

    await rows[1].trigger('click');
    await flushPromises();
    expect(FlowsAPI.getExecution).toHaveBeenLastCalledWith(7, 1);
    expect(wrapper.find('[data-test="detail"]').text()).toBe('1');
    wrapper.unmount();
  });

  it('selects the run opened from the Fluxos screen, even off the first page', async () => {
    FlowsAPI.getExecutions.mockResolvedValue(page([row(2), row(1)]));
    const wrapper = mount(FlowExecutions, {
      props: { flowId: 7, initialExecutionId: 99 },
      global: {
        plugins: [createStore({})],
        stubs: { ExecutionDetail: ExecutionDetailStub },
      },
    });
    await flushPromises();

    expect(FlowsAPI.getExecution).toHaveBeenCalledWith(7, 99);
    expect(wrapper.find('[data-test="detail"]').text()).toBe('99');
    wrapper.unmount();
  });

  it('reloads with the filters and selects the first match', async () => {
    FlowsAPI.getExecutions.mockResolvedValueOnce(page([row(2), row(1)]));
    const wrapper = mountList();
    await flushPromises();

    FlowsAPI.getExecutions.mockResolvedValueOnce(
      page([row(1, { status: 'failed' })])
    );
    wrapper.findComponent(ExecutionFilters).vm.$emit('update:modelValue', {
      status: 'failed',
      startedFrom: '2026-11-30T09:00',
      startedTo: '',
    });
    await flushPromises();

    expect(FlowsAPI.getExecutions).toHaveBeenLastCalledWith(7, {
      page: 1,
      status: 'failed',
      started_from: new Date('2026-11-30T09:00').getTime() / 1000,
    });
    expect(wrapper.findAll('[data-test="execution-row"]')).toHaveLength(1);
    expect(FlowsAPI.getExecution).toHaveBeenLastCalledWith(7, 1);
    wrapper.unmount();
  });

  it('shows the empty state with a hint when filters are active', async () => {
    FlowsAPI.getExecutions.mockResolvedValue(page([]));
    const wrapper = mountList();
    await flushPromises();
    expect(wrapper.find('[data-test="executions-empty"]').text()).toContain(
      'No executions'
    );
    expect(FlowsAPI.getExecution).not.toHaveBeenCalled();

    wrapper.findComponent(ExecutionFilters).vm.$emit('update:modelValue', {
      status: 'stopped',
      startedFrom: '',
      startedTo: '',
    });
    await flushPromises();
    expect(wrapper.find('[data-test="executions-empty"]').text()).toContain(
      'No execution matches the filters'
    );
    wrapper.unmount();
  });

  it('loads the next page', async () => {
    FlowsAPI.getExecutions.mockResolvedValueOnce(page([row(3), row(2)], true));
    const wrapper = mountList();
    await flushPromises();

    FlowsAPI.getExecutions.mockResolvedValueOnce(page([row(1)], false));
    await wrapper.find('[data-test="executions-load-more"]').trigger('click');
    await flushPromises();

    expect(FlowsAPI.getExecutions).toHaveBeenLastCalledWith(7, { page: 2 });
    expect(wrapper.findAll('[data-test="execution-row"]')).toHaveLength(3);
    expect(wrapper.find('[data-test="executions-load-more"]').exists()).toBe(
      false
    );
    wrapper.unmount();
  });

  it('stops an unfinished run and reloads it', async () => {
    FlowsAPI.getExecutions.mockResolvedValue(
      page([row(1, { status: 'waiting', ended_at: null })])
    );
    FlowsAPI.stopExecution.mockResolvedValue({
      data: row(1, { status: 'stopped' }),
    });
    const wrapper = mountList();
    await flushPromises();

    wrapper.findComponent(ExecutionDetailStub).vm.$emit('stop');
    await flushPromises();

    expect(FlowsAPI.stopExecution).toHaveBeenCalledWith(1);
    expect(FlowsAPI.getExecution).toHaveBeenCalledTimes(2);
    expect(wrapper.find('[data-test="execution-row"]').text()).toContain(
      'Canceled'
    );
    wrapper.unmount();
  });
});
