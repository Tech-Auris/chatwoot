import { mount, flushPromises } from '@vue/test-utils';
import ConversationFlowPanel from '../ConversationFlowPanel.vue';
import FlowsAPI from 'dashboard/api/flows';

const dispatch = vi.fn();

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    te: () => true,
    locale: { value: 'en' },
  }),
}));
vi.mock('dashboard/api/flows', () => ({
  default: {
    getConversationExecutions: vi.fn(),
    startInConversation: vi.fn(),
    stopExecution: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: true }, isManager: { value: false } }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: (name, params, query) => ({ name, params, query }),
  }),
}));

const execution = overrides => ({
  id: 9,
  flow_id: 1,
  flow_name: 'Atendimento',
  flow_version_number: 3,
  test: false,
  status: 'waiting',
  waiting_for: 'reply',
  current_node: { id: 'n_ab', type: 'menu', name: 'Menu inicial' },
  next_on_transfer: null,
  due_at: null,
  started_by: 'trigger',
  ended_reason: null,
  started_at: 1732900000,
  ended_at: null,
  ...overrides,
});

const respond = current => {
  FlowsAPI.getConversationExecutions.mockResolvedValue({
    data: {
      current,
      previous: [],
      events: [],
      available_flows: [{ id: 2, name: 'Triagem', status: 'active' }],
    },
  });
};

const dialogOpen = vi.fn();
const dialogClose = vi.fn();

const mountPanel = async () => {
  const wrapper = mount(ConversationFlowPanel, {
    props: { conversationId: 42 },
    global: {
      stubs: {
        Dialog: {
          name: 'Dialog',
          template: '<div />',
          methods: { open: dialogOpen, close: dialogClose },
        },
        Select: { template: '<div />' },
        RouterLink: { template: '<a><slot /></a>' },
      },
    },
  });
  await flushPromises();
  return wrapper;
};

describe('ConversationFlowPanel', () => {
  beforeEach(() => vi.clearAllMocks());

  it('shows the Secretária state, where the transfer leads and the start', async () => {
    respond(
      execution({
        waiting_for: 'secretary',
        current_node: { id: 'n_s', type: 'secretary', name: 'Secretária' },
        next_on_transfer: { id: 'n_cd', type: 'transfer', name: 'Recepção' },
      })
    );
    const wrapper = await mountPanel();

    expect(FlowsAPI.getConversationExecutions).toHaveBeenCalledWith(42);
    expect(wrapper.find('[data-test="flow-situation"]').text()).toBe(
      'FLOW_CONVERSATION.SITUATION.SECRETARY'
    );
    expect(wrapper.find('[data-test="flow-next-step"]').text()).toContain(
      'Recepção'
    );
    expect(wrapper.find('[data-test="flow-start"]').exists()).toBe(true);
    expect(wrapper.text()).toContain(
      'FLOW_CONVERSATION.START.REPLACES_SECRETARY'
    );
  });

  it('hides the start while a flow drives the conversation', async () => {
    respond(execution());
    const wrapper = await mountPanel();

    expect(wrapper.find('[data-test="flow-situation"]').text()).toBe(
      'FLOW_CONVERSATION.SITUATION.WAITING_REPLY'
    );
    expect(wrapper.find('[data-test="flow-start"]').exists()).toBe(false);
  });

  it('offers the start when there is no execution', async () => {
    respond(null);
    const wrapper = await mountPanel();

    expect(wrapper.text()).toContain('FLOW_CONVERSATION.CURRENT.EMPTY');
    expect(wrapper.find('[data-test="flow-start"]').exists()).toBe(true);
  });

  it('stops the flow after the confirmation and clears the conversation badge', async () => {
    respond(execution());
    FlowsAPI.stopExecution.mockResolvedValue({
      data: execution({ status: 'stopped', ended_at: 1732900500 }),
    });
    const wrapper = await mountPanel();

    await wrapper.find('[data-test="flow-stop"]').trigger('click');
    expect(dialogOpen).toHaveBeenCalled();

    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();

    expect(FlowsAPI.stopExecution).toHaveBeenCalledWith(9);
    expect(dispatch).toHaveBeenCalledWith('updateConversationFlowExecution', {
      conversationId: 42,
      flowExecution: null,
    });
    expect(FlowsAPI.getConversationExecutions).toHaveBeenCalledTimes(2);
  });
});
