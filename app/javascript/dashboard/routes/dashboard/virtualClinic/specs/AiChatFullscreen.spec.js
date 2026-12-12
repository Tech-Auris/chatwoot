import { describe, it, expect, vi, beforeEach } from 'vitest';
import { reactive, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import AiChatFullscreen from '../components/AiChatFullscreen.vue';

const replace = vi.fn();
const configs = ref({});
const load = vi.fn();
const markSeen = vi.fn();
const route = reactive({
  name: 'internal_chat_ai',
  params: { accountId: '1', persona: 'manager' },
  query: {},
});

vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ replace }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: name =>
    name === 'getCurrentUser' ? ref({ id: 7 }) : ref({ manager: 2 }),
}));
vi.mock('../composables/useVirtualClinicConfig', () => ({
  useVirtualClinicConfig: () => ({ configs, load }),
}));
vi.mock('../composables/useHelenaNews', () => ({
  useHelenaNews: () => ({
    notifications: ref([{ id: 1 }]),
    release: ref(null),
    markSeen,
  }),
}));

const member = (persona, name) => ({
  persona,
  name,
  suggestions: [],
  chat_access: true,
  chat_enabled: true,
});
const helena = member('manager', 'Helena');
const clara = member('secretary', 'Clara');
const withTeam = chatEnabled => {
  load.mockImplementation(async () => {
    configs.value = {
      1: {
        chat_enabled: chatEnabled,
        members: [clara, helena].map(m => ({
          ...m,
          chat_enabled: chatEnabled,
        })),
      },
    };
  });
};

const mountPage = () =>
  mount(AiChatFullscreen, { global: { stubs: { AiChatPanel: true } } });
const panel = wrapper => wrapper.findComponent({ name: 'AiChatPanel' });

describe('AiChatFullscreen', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    configs.value = {};
    route.params.persona = 'manager';
    route.query = {};
  });

  it('opens the teammate of the URL with her news, once', async () => {
    withTeam(true);
    const wrapper = mountPage();
    await flushPromises();

    expect(panel(wrapper).props('member')).toEqual(helena);
    expect(panel(wrapper).props('alertCount')).toBe(2);
    expect(panel(wrapper).props('news').notifications).toEqual([{ id: 1 }]);
    expect(markSeen).toHaveBeenCalledTimes(1);
    expect(replace).not.toHaveBeenCalled();
  });

  it('switches teammate when the chat list changes the URL', async () => {
    withTeam(true);
    const wrapper = mountPage();
    await flushPromises();

    route.params.persona = 'secretary';
    await flushPromises();

    expect(panel(wrapper).props('member')).toEqual(clara);
    expect(panel(wrapper).props('news')).toBeNull();
  });

  it('passes the question picked on the map and drops it once asked', async () => {
    withTeam(true);
    route.query = { question: 'Como foi novembro?' };
    const wrapper = mountPage();
    await flushPromises();

    expect(panel(wrapper).props('question')).toBe('Como foi novembro?');
    panel(wrapper).vm.$emit('asked');
    expect(replace).toHaveBeenCalledWith({ query: {} });
  });

  it('sends whoever cannot talk to the team to the map', async () => {
    withTeam(false);
    const wrapper = mountPage();
    await flushPromises();

    expect(panel(wrapper).exists()).toBe(false);
    expect(replace).toHaveBeenCalledWith({
      name: 'virtual_clinic_index',
      params: { accountId: '1' },
      query: { member: 'manager' },
    });
  });
});
