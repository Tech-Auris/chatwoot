import { describe, it, expect, vi, beforeEach } from 'vitest';
import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import AiChatFullscreen from '../components/AiChatFullscreen.vue';

const push = vi.fn();
const configs = ref({});
const load = vi.fn();

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1', persona: 'manager' } }),
  useRouter: () => ({ push }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref({ manager: 2 }),
}));
vi.mock('../composables/useVirtualClinicConfig', () => ({
  useVirtualClinicConfig: () => ({ configs, load }),
}));

const helena = { persona: 'manager', name: 'Helena', suggestions: [] };
const withTeam = chatEnabled => {
  load.mockImplementation(async () => {
    configs.value = {
      1: { chat_enabled: chatEnabled, members: [helena] },
    };
  });
};

const mountPage = () =>
  mount(AiChatFullscreen, { global: { stubs: { AiChatPanel: true } } });

describe('AiChatFullscreen', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    configs.value = {};
  });

  it('opens the teammate of the URL in full screen', async () => {
    withTeam(true);
    const wrapper = mountPage();
    await flushPromises();

    const panel = wrapper.findComponent({ name: 'AiChatPanel' });
    expect(panel.props('member')).toEqual(helena);
    expect(panel.props('fullscreen')).toBe(true);
    expect(panel.props('alertCount')).toBe(2);
    expect(push).not.toHaveBeenCalled();
  });

  it('goes back to the map panel on the same teammate', async () => {
    withTeam(true);
    const wrapper = mountPage();
    await flushPromises();

    wrapper.findComponent({ name: 'AiChatPanel' }).vm.$emit('toggleFullscreen');

    expect(push).toHaveBeenCalledWith({
      name: 'virtual_clinic_index',
      params: { accountId: '1' },
      query: { member: 'manager' },
    });
  });

  it('sends whoever cannot talk to the team to the map', async () => {
    withTeam(false);
    const wrapper = mountPage();
    await flushPromises();

    expect(wrapper.findComponent({ name: 'AiChatPanel' }).exists()).toBe(false);
    expect(push).toHaveBeenCalledWith(
      expect.objectContaining({ name: 'virtual_clinic_index' })
    );
  });
});
