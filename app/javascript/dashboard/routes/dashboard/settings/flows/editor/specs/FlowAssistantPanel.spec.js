import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import FlowsAPI from 'dashboard/api/flows';
import FlowAssistantPanel from '../FlowAssistantPanel.vue';

vi.mock('dashboard/api/flows', () => ({ default: { assistant: vi.fn() } }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: 1 } }),
}));

const graph = {
  nodes: [{ id: 'start', type: 'start', data: {} }],
  edges: [],
};

const mountPanel = (available = true) =>
  mount(FlowAssistantPanel, {
    props: { flowId: 7, graph, trigger: { type: 'manual' }, available },
    global: {
      plugins: [
        createStore({
          modules: {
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
          },
        }),
      ],
      stubs: { RouterLink: { template: '<a><slot /></a>' } },
    },
  });

describe('FlowAssistantPanel', () => {
  beforeEach(() => FlowsAPI.assistant.mockResolvedValue({}));

  it('asks to set up OpenAI when the account has no key', () => {
    const wrapper = mountPanel(false);
    expect(wrapper.find('[data-test="assistant-setup"]').text()).toContain(
      'Set up OpenAI'
    );
    expect(wrapper.find('textarea').exists()).toBe(false);
  });

  it('keeps the composer pinned below the scrolling message list', () => {
    const composer = mountPanel().find('[data-test="flow-assistant-composer"]');
    expect(composer.classes()).toContain('shrink-0');
    expect(composer.find('textarea').exists()).toBe(true);
    const list = composer.element.previousElementSibling;
    expect(list.classList).toContain('overflow-y-auto');
    expect(list.classList).toContain('min-h-0');
  });

  it('sends the chat with the draft and applies the proposed flow', async () => {
    const wrapper = mountPanel();
    await wrapper
      .findAll('button')
      .find(b => b.text().includes('Create'))
      .trigger('click');
    await flushPromises();

    const [flowId, payload] = FlowsAPI.assistant.mock.calls[0];
    expect(flowId).toBe(7);
    expect(payload.messages).toEqual([
      { role: 'user', content: expect.stringContaining('Create a flow') },
    ]);
    expect(payload.draft_graph).toEqual(graph);
    expect(wrapper.text()).toContain('Thinking');

    const proposal = {
      nodes: [...graph.nodes, { id: 'n_msg', type: 'message', data: {} }],
      edges: [],
    };
    emitter.emit(BUS_EVENTS.FLOW_ASSISTANT_REPLY, {
      request_id: 'other',
      reply: 'no',
    });
    emitter.emit(BUS_EVENTS.FLOW_ASSISTANT_REPLY, {
      request_id: payload.request_id,
      reply: 'Here it is',
      graph: proposal,
      trigger: null,
      issues: [{ code: 'missing_edge' }],
    });
    await flushPromises();

    expect(wrapper.text()).toContain('Here it is');
    expect(wrapper.text()).not.toContain('Thinking');
    const card = wrapper.find('[data-test="assistant-proposal"]');
    expect(card.text()).toContain('Proposed flow: 1 blocks');
    expect(card.text()).toContain('1 item(s) to fill in');

    await card.find('button').trigger('click');
    expect(wrapper.emitted('apply')[0][0]).toEqual({
      graph: proposal,
      trigger: null,
    });
    expect(card.text()).toContain('Applied');
  });

  it('shows the error the assistant came back with', async () => {
    const wrapper = mountPanel();
    await wrapper.find('textarea').setValue('Explain');
    await wrapper.find('textarea').trigger('keydown', { key: 'Enter' });
    await flushPromises();
    const { request_id: requestId } = FlowsAPI.assistant.mock.calls.at(-1)[1];

    emitter.emit(BUS_EVENTS.FLOW_ASSISTANT_REPLY, {
      request_id: requestId,
      error: 'key_refused',
    });
    await flushPromises();
    expect(wrapper.text()).toContain('OpenAI refused the account key');
  });
});
