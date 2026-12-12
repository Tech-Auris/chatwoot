import { describe, it, expect, vi, beforeEach } from 'vitest';
import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import AiTeamChatList from '../components/AiTeamChatList.vue';

const push = vi.fn();
const configs = ref({});

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
  useRouter: () => ({ push }),
}));
vi.mock('../composables/useVirtualClinicConfig', () => ({
  useVirtualClinicConfig: () => ({ configs, load: vi.fn() }),
}));

const team = chatEnabled => ({
  1: {
    manages_team: true,
    chat_enabled: chatEnabled,
    members: [
      {
        persona: 'manager',
        name: 'Helena',
        chat_access: true,
        chat_enabled: chatEnabled,
      },
    ],
  },
});

const clickHelena = async () => {
  const wrapper = mount(AiTeamChatList, { global: { stubs: { Icon: true } } });
  await flushPromises();
  await wrapper.find('button').trigger('click');
};

describe('AiTeamChatList', () => {
  beforeEach(() => vi.clearAllMocks());

  it('opens the teammate in full screen inside the chat', async () => {
    configs.value = team(true);
    await clickHelena();

    expect(push).toHaveBeenCalledWith({
      name: 'internal_chat_ai',
      params: { accountId: '1', persona: 'manager' },
    });
  });

  it('goes to the map when the chat with the team is off', async () => {
    configs.value = team(false);
    await clickHelena();

    expect(push).toHaveBeenCalledWith({
      name: 'virtual_clinic_index',
      params: { accountId: '1' },
      query: { member: 'manager' },
    });
  });
});
