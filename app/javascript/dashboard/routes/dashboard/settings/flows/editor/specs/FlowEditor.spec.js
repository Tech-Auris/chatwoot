import { reactive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsAPI from 'dashboard/api/flows';
import FlowEditor from '../FlowEditor.vue';

vi.mock('dashboard/api/flows', () => ({
  default: { show: vi.fn(), update: vi.fn(), publish: vi.fn() },
}));
const route = reactive({ params: { flowId: '7' }, query: {} });
const router = {
  push: vi.fn(),
  replace: vi.fn(({ query }) => {
    route.query = query;
  }),
};
// Hoisted by Vitest; the factory only reads these when the editor mounts.
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => router,
}));

// jsdom has no ResizeObserver nor DOMMatrixReadOnly; Vue Flow only needs them to measure nodes.
window.ResizeObserver ||= function ResizeObserver() {
  return { observe: () => {}, unobserve: () => {}, disconnect: () => {} };
};
window.DOMMatrixReadOnly ||= function DOMMatrixReadOnly() {
  return { m22: 1 };
};

const mountEditor = async (flowFields = {}) => {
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
      published_version: { id: 1, number: 3 },
      has_unpublished_changes: true,
      lock_version: 1,
      trigger: { type: 'conversation_started' },
      settings: { max_attempts: 3, no_reply: { timeout_minutes: 30 } },
      updated_at: 1732900000,
      ...flowFields,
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
      accounts: {
        namespaced: true,
        getters: {
          getAccount: () => id => ({ id }),
          isFeatureEnabledonAccount: () => () => false,
        },
      },
      globalConfig: {
        namespaced: true,
        getters: { isOnChatwootCloud: () => false },
      },
      flows: {
        namespaced: true,
        getters: { getFlows: () => [{ id: 1, tags: ['marketing'] }] },
        actions: { get: () => {} },
      },
    },
  });
  const wrapper = mount(FlowEditor, {
    global: {
      plugins: [store],
      stubs: { FlowExecutions: true },
      directives: {
        onClickaway: {},
        dompurifyHtml: (el, { value }) => {
          el.innerHTML = value;
        },
      },
    },
    attachTo: document.body,
  });
  await flushPromises();
  await flushPromises();
  return wrapper;
};

describe('FlowEditor', () => {
  beforeEach(() => {
    route.query = {};
  });

  it('renders the top bar, the blocks and the live warnings', async () => {
    const wrapper = await mountEditor();
    const text = wrapper.text();

    expect(FlowsAPI.show).toHaveBeenCalledWith('7');
    expect(text).toContain('Contact starts a conversation');
    expect(text).toContain('Active · version 3');
    expect(text).toContain('Publish version 4');
    expect(text).toContain('end: stays with the team');
    // menu: option and invalid outputs unconnected, no_reply default, unreachable
    expect(text).toContain('Warnings (4)');
    wrapper.unmount();
  });

  it('fills the dashboard area instead of the viewport so top banners do not push it off screen', async () => {
    const wrapper = await mountEditor();
    const root = wrapper.element;

    expect(root.classList).toContain('h-full');
    expect(root.classList).toContain('min-h-0');
    expect(root.classList).not.toContain('h-screen');
    expect(wrapper.find('.vue-flow__minimap').classes()).toContain(
      '!bg-n-solid-2'
    );
    wrapper.unmount();
  });

  it('switches to the Executions tab through the URL and back', async () => {
    const wrapper = await mountEditor();
    const tabs = wrapper.findAll('[data-test="flow-editor-tabs"] button');
    expect(tabs.map(tab => tab.text())).toEqual(['Editor', 'Executions']);
    expect(wrapper.find('flow-executions-stub').exists()).toBe(false);

    await tabs[1].trigger('click');
    expect(router.replace).toHaveBeenLastCalledWith({
      query: { tab: 'executions' },
    });
    expect(
      wrapper.findComponent({ name: 'FlowExecutions' }).props('flowId')
    ).toBe(7);
    // The editor stays mounted, hidden, so going back is instant.
    expect(wrapper.find('.vue-flow').isVisible()).toBe(false);
    expect(wrapper.text()).toContain('Publish version 4');

    await tabs[0].trigger('click');
    expect(router.replace).toHaveBeenLastCalledWith({
      query: { tab: undefined },
    });
    expect(wrapper.find('flow-executions-stub').exists()).toBe(false);
    expect(wrapper.find('.vue-flow').isVisible()).toBe(true);
    wrapper.unmount();
  });

  it('opens the blocks from + only, adds a note and keeps export/import in the ⋯ menu', async () => {
    const wrapper = await mountEditor();
    const palette = () => wrapper.findComponent({ name: 'BlockPalette' });
    expect(palette().exists()).toBe(false);

    await wrapper.find('button[title="Add block"]').trigger('click');
    expect(palette().exists()).toBe(true);
    expect(palette().text()).toContain('Message');

    await wrapper.find('button[title="Add sticky note"]').trigger('click');
    await flushPromises();
    expect(wrapper.findComponent({ name: 'StickyNode' }).exists()).toBe(true);
    expect(wrapper.text()).toContain('Double-click to edit');
    // Notes never count as warnings.
    expect(wrapper.text()).toContain('Warnings (4)');

    expect(wrapper.text()).not.toContain('Export JSON');
    await wrapper.find('button[title="More options"]').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Export JSON');
    expect(wrapper.text()).toContain('Import JSON');
    expect(wrapper.text()).toContain('Flow settings');
    // The Configurações live in the ⋯ menu, not on the canvas.
    expect(wrapper.find('.vue-flow__node-settings').exists()).toBe(false);
    wrapper.unmount();
  });

  it('opens a new flow empty, on "Add first step", until a gatilho is picked', async () => {
    const wrapper = await mountEditor({ trigger: { type: null } });
    const start = () => wrapper.find('.vue-flow__node-start');
    expect(start().exists()).toBe(false);

    await wrapper.find('[data-test="first-step"]').trigger('click');
    const palette = wrapper.findComponent({ name: 'BlockPalette' });
    expect(palette.text()).toContain('Attendance');
    // Only gatilhos before the first step.
    expect(palette.text()).not.toContain('Message');

    await wrapper
      .findAll('[data-test="trigger-groups"] button')
      .find(button => button.text().includes('Integrations'))
      .trigger('click');
    await wrapper
      .findAll('[data-test="trigger-group"] button')
      .find(button => button.text().includes('Manual'))
      .trigger('click');
    await flushPromises();

    expect(start().exists()).toBe(true);
    expect(wrapper.find('[data-test="first-step"]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('offers "Test" on a conversation only for flows that run per contact', async () => {
    const testButton = wrapper =>
      wrapper.findAll('button').find(button => button.text() === 'Test');

    const perContact = await mountEditor();
    expect(testButton(perContact)).toBeTruthy();
    perContact.unmount();

    const once = await mountEditor({
      trigger: { type: 'manual', run_mode: 'once' },
    });
    expect(testButton(once)).toBeUndefined();
    once.unmount();
  });

  it('shows the name as text and edits it on click', async () => {
    const wrapper = await mountEditor();
    const nameButton = wrapper.find('button[title="Click to rename"]');
    expect(nameButton.text()).toBe('Atendimento');
    expect(wrapper.find('input[type="text"]').exists()).toBe(false);

    await nameButton.trigger('click');
    const input = wrapper.find('input[type="text"]');
    expect(input.element.value).toBe('Atendimento');

    await input.setValue('Triagem');
    await input.trigger('blur');
    expect(wrapper.find('button[title="Click to rename"]').text()).toBe(
      'Triagem'
    );
    wrapper.unmount();
  });

  it('shows the gatilho on the Início and swaps it from the + (Atendimento → Conversa criada)', async () => {
    const wrapper = await mountEditor();
    const start = () => wrapper.find('.vue-flow__node-start');
    expect(start().text()).toContain('Attendance');
    expect(start().text()).toContain('Contact starts a conversation');

    await wrapper.find('button[title="Add block"]').trigger('click');
    const groupButton = wrapper
      .findAll('[data-test="trigger-groups"] button')
      .find(button => button.text().includes('Attendance'));
    await groupButton.trigger('click');
    const eventButton = wrapper
      .findAll('[data-test="trigger-group"] button')
      .find(button => button.text().includes('Conversation created'));
    await eventButton.trigger('click');
    await flushPromises();

    expect(start().text()).toContain('Conversation created');
    wrapper.unmount();
  });

  it('deletes the gatilho keeping the blocks, until a new one is picked', async () => {
    const wrapper = await mountEditor();
    const { setupState } = wrapper.vm.$;
    setupState.removeTrigger();
    await flushPromises();

    expect(setupState.flow.trigger.type).toBeNull();
    expect(wrapper.find('.vue-flow__node-start').exists()).toBe(false);
    expect(wrapper.find('[data-test="first-step"]').exists()).toBe(true);
    expect(setupState.nodes.map(node => node.id)).toEqual(
      expect.arrayContaining(['n_s', 'n_m'])
    );
    expect(setupState.edges.map(edge => edge.id)).toContain('e_1');
    wrapper.unmount();
  });

  it('opens the "+" on the gatilhos only for "Change trigger"', async () => {
    const wrapper = await mountEditor();
    wrapper.vm.$.setupState.changeTrigger();
    await flushPromises();

    const palette = wrapper.findComponent({ name: 'BlockPalette' });
    expect(palette.props('triggersOnly')).toBe(true);

    palette.vm.$emit('close');
    await flushPromises();
    await wrapper.find('button[title="Add block"]').trigger('click');
    expect(
      wrapper.findComponent({ name: 'BlockPalette' }).props('triggersOnly')
    ).toBe(false);
    wrapper.unmount();
  });

  it('opens on the Executions tab when the URL asks for it', async () => {
    route.query = { tab: 'executions' };
    const wrapper = await mountEditor();
    expect(wrapper.find('flow-executions-stub').exists()).toBe(true);
    wrapper.unmount();
  });
});
