import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsAPI from 'dashboard/api/flows';
import FlowEditor from '../FlowEditor.vue';

vi.mock('dashboard/api/flows', () => ({
  default: { show: vi.fn(), update: vi.fn(), publish: vi.fn() },
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { flowId: '7' } }),
  useRouter: () => ({ push: vi.fn() }),
}));

// jsdom has no ResizeObserver; Vue Flow only needs it to measure nodes.
window.ResizeObserver ||= function ResizeObserver() {
  return { observe: () => {}, unobserve: () => {}, disconnect: () => {} };
};

describe('FlowEditor', () => {
  it('renders the top bar, the blocks and the live warnings', async () => {
    window.matchMedia ||= () => ({
      matches: false,
      addEventListener() {},
      removeEventListener() {},
    });
    FlowsAPI.show.mockResolvedValue({
      data: {
        id: 7,
        name: 'Atendimento',
        status: 'active',
        system_key: 'default_attendance',
        published_version: { id: 1, number: 3 },
        has_unpublished_changes: true,
        lock_version: 1,
        trigger: { type: 'conversation_started' },
        settings: { max_attempts: 3, no_reply: { timeout_minutes: 30 } },
        updated_at: 1732900000,
        draft_graph: {
          nodes: [
            { id: 'start', type: 'start', position: { x: 0, y: 0 }, data: {} },
            {
              id: 'settings',
              type: 'settings',
              position: { x: 0, y: -200 },
              data: {},
            },
            {
              id: 'n_s',
              type: 'secretary',
              position: { x: 300, y: 0 },
              data: {},
            },
            {
              id: 'n_m',
              type: 'menu',
              position: { x: 600, y: 0 },
              data: { content: 'Oi', options: [{ id: 'a', title: 'A' }] },
            },
          ],
          edges: [
            { id: 'e_1', source: 'start', sourceHandle: 'out', target: 'n_s' },
          ],
          viewport: { x: 0, y: 0, zoom: 1 },
        },
      },
    });
    const store = createStore({
      modules: {
        teams: {
          namespaced: true,
          getters: { getTeams: () => [] },
          actions: { get: () => {} },
        },
        agents: {
          namespaced: true,
          getters: { getAgents: () => [] },
          actions: { get: () => {} },
        },
        inboxes: { namespaced: true, getters: { getInboxes: () => [] } },
      },
    });
    const wrapper = mount(FlowEditor, {
      global: { plugins: [store] },
      attachTo: document.body,
    });
    await flushPromises();
    await flushPromises();
    const text = wrapper.text();

    expect(FlowsAPI.show).toHaveBeenCalledWith('7');
    expect(text).toContain('Default');
    expect(text).toContain('Active · version 3');
    expect(text).toContain('Publish version 4');
    expect(text).toContain('end: stays with the team');
    // menu: option and invalid outputs unconnected, no_reply default, unreachable
    expect(text).toContain('Warnings (4)');
    wrapper.unmount();
  });
});
