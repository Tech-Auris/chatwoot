import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import InternalChatLayout from '../InternalChatLayout.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const route = {
  name: 'internal_chat_home',
  params: { accountId: '1' },
};
vi.mock('vue-router', () => ({ useRoute: () => route }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

let account = {};
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({
    dispatch: vi.fn(() => Promise.resolve()),
    getters: {
      'accounts/getAccount': () => account,
      'internalChat/getChannelById': () => null,
    },
  }),
}));
const memoryOpen = ref(true);
vi.mock(
  'dashboard/routes/dashboard/virtualClinic/composables/useMemoryPanel',
  () => ({
    useMemoryPanel: () => ({ open: memoryOpen, toggle: vi.fn() }),
  })
);
vi.mock(
  'dashboard/routes/dashboard/virtualClinic/composables/useVirtualClinicConfig',
  () => ({
    useVirtualClinicConfig: () => ({ configs: { value: {} }, load: vi.fn() }),
  })
);

const mountLayout = () =>
  mount(InternalChatLayout, {
    global: {
      stubs: {
        VirtualClinicShell: { template: '<div><slot /></div>' },
        ChannelSidebar: { template: '<div data-test="channel-sidebar" />' },
        TeamSidebar: { template: '<div data-test="team-sidebar" />' },
        TeamHome: { template: '<div data-test="team-home" />' },
        MemoryPanel: { template: '<div data-test="memory-panel" />' },
        ChannelView: true,
        Icon: true,
        'router-view': true,
      },
    },
  });

describe('InternalChatLayout', () => {
  beforeEach(() => {
    memoryOpen.value = true;
  });

  it('keeps the internal chat as it is on accounts without Auris Agents', async () => {
    account = { virtual_clinic_enabled: false };
    const wrapper = mountLayout();
    await flushPromises();

    expect(wrapper.find('[data-test="channel-sidebar"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="team-sidebar"]').exists()).toBe(false);
    expect(wrapper.find('[data-test="memory-panel"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('INTERNAL_CHAT.EMPTY_STATE.TITLE');
  });

  it('shows the Equipe screen in three columns with Auris Agents', async () => {
    account = { virtual_clinic_enabled: true };
    const wrapper = mountLayout();
    await flushPromises();

    expect(wrapper.find('[data-test="team-sidebar"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="team-home"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="memory-panel"]').exists()).toBe(true);
  });

  it('folds the memory column', async () => {
    account = { virtual_clinic_enabled: true };
    memoryOpen.value = false;
    const wrapper = mountLayout();
    await flushPromises();

    expect(wrapper.find('[data-test="memory-panel"]').exists()).toBe(false);
  });
});
