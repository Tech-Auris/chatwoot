import { computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { FLOW_EDITOR_CONTEXT } from '../../context';
import ExecutionDetail from '../ExecutionDetail.vue';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: { value: 1 } }),
}));

// jsdom has no ResizeObserver; Vue Flow only needs it to measure nodes.
window.ResizeObserver ||= function ResizeObserver() {
  return { observe: () => {}, unobserve: () => {}, disconnect: () => {} };
};

const graph = {
  nodes: [
    { id: 'start', type: 'start', position: { x: 0, y: 0 }, data: {} },
    {
      id: 'n_m',
      type: 'menu',
      position: { x: 300, y: 0 },
      data: { name: 'Menu', options: [{ id: 'a', title: 'Agendar' }] },
    },
    { id: 'n_e', type: 'end', position: { x: 600, y: 0 }, data: {} },
  ],
  edges: [{ id: 'e_1', source: 'start', sourceHandle: 'out', target: 'n_m' }],
  viewport: { x: 0, y: 0, zoom: 1 },
};

const execution = overrides => ({
  id: 5,
  flow_version_number: 2,
  test: true,
  status: 'waiting',
  current_node: { id: 'n_m', type: 'menu', name: 'Menu' },
  started_by: 'test',
  ended_reason: null,
  started_at: 1764500000,
  ended_at: null,
  contact: { id: 3, name: 'Maria' },
  conversation_display_id: 12,
  graph,
  events: [
    {
      id: 1,
      kind: 'node_entered',
      node_id: 'n_m',
      node_type: 'menu',
      data: { node_name: 'Menu' },
      created_at: 1764500001,
    },
  ],
  ...overrides,
});

const mountDetail = props =>
  mount(ExecutionDetail, {
    props,
    attachTo: document.body,
    global: {
      provide: {
        [FLOW_EDITOR_CONTEXT]: {
          referenceContext: computed(() => ({
            flow: {},
            teams: [],
            agents: [],
            inboxes: [],
          })),
        },
      },
    },
  });

describe('ExecutionDetail', () => {
  it('shows an unfinished run with its log, graph and stop action', async () => {
    const wrapper = mountDetail({ execution: execution() });
    await flushPromises();
    const text = wrapper.text();

    expect(text).toContain('Waiting');
    expect(text).toContain('Maria');
    expect(text).toContain('Current block: Menu');
    expect(
      wrapper.find('a[href="/app/accounts/1/conversations/12"]').exists()
    ).toBe(true);
    expect(wrapper.find('[data-test="execution-log"]').text()).toContain(
      'Entered the block Menu'
    );
    expect(wrapper.findAll('.vue-flow__node')).toHaveLength(3);
    expect(wrapper.find('.vue-flow__node.ring-n-blue-9').exists()).toBe(true);

    await wrapper.find('[data-test="execution-stop"]').trigger('click');
    expect(wrapper.emitted('stop')).toHaveLength(1);
    wrapper.unmount();
  });

  it('shows why an ended run stopped and marks the broken block', async () => {
    const wrapper = mountDetail({
      execution: execution({
        status: 'failed',
        ended_reason: 'error',
        ended_at: 1764500030,
        current_node: null,
      }),
    });
    await flushPromises();

    expect(wrapper.find('[data-test="execution-stop"]').exists()).toBe(false);
    expect(wrapper.find('[data-test="execution-ended-reason"]').text()).toBe(
      'Execution error'
    );
    expect(wrapper.text()).toContain('Duration 30s');
    expect(wrapper.find('.vue-flow__node.ring-n-ruby-9').exists()).toBe(true);
    wrapper.unmount();
  });
});
