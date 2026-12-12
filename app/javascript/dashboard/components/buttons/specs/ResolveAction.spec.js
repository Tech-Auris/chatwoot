import { mount, flushPromises } from '@vue/test-utils';
import { computed } from 'vue';
import ResolveAction from '../ResolveAction.vue';
import { useAlert } from 'dashboard/composables';

const dispatch = vi.fn();

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useStoreGetters: () => ({
    getSelectedChat: computed(() => ({
      id: 1,
      status: 'open',
      custom_attributes: {},
    })),
  }),
}));
vi.mock('dashboard/composables/emitter', () => ({ useEmitter: vi.fn() }));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock('dashboard/composables/useConversationRequiredAttributes', () => ({
  useConversationRequiredAttributes: () => ({
    checkMissingAttributes: () => ({ hasMissing: false, missing: [] }),
  }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mountComponent = () =>
  mount(ResolveAction, {
    global: {
      stubs: {
        ConversationResolveAttributesModal: true,
        Button: {
          props: ['isLoading'],
          emits: ['click'],
          template:
            '<button :data-loading="isLoading" @click="$emit(\'click\')"></button>',
        },
      },
    },
  });

describe('ResolveAction', () => {
  beforeEach(() => {
    dispatch.mockReset();
    useAlert.mockReset();
  });

  it('shows the success alert when the status change is saved', async () => {
    dispatch.mockResolvedValue();
    const wrapper = mountComponent();

    await wrapper.find('button').trigger('click');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('toggleStatus', {
      conversationId: 1,
      status: 'resolved',
      snoozedUntil: undefined,
    });
    expect(useAlert).toHaveBeenCalledWith('CONVERSATION.CHANGE_STATUS');
  });

  it('shows the failure alert and stops loading when the request fails', async () => {
    dispatch.mockRejectedValue(new Error('timeout'));
    const wrapper = mountComponent();

    await wrapper.find('button').trigger('click');
    await flushPromises();

    expect(useAlert).toHaveBeenCalledWith('CONVERSATION.CHANGE_STATUS_FAILED');
    expect(useAlert).not.toHaveBeenCalledWith('CONVERSATION.CHANGE_STATUS');
    expect(wrapper.find('button').attributes('data-loading')).toBe('false');
  });
});
