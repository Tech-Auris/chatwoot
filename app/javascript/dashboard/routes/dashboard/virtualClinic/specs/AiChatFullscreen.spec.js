import { describe, it, expect, vi, beforeEach } from 'vitest';
import { reactive, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import AiChatFullscreen from '../components/AiChatFullscreen.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face: () => '' }),
}));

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
const withTeam = (chatEnabled, extra = {}) => {
  load.mockImplementation(async () => {
    configs.value = {
      1: {
        ...extra,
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
  mount(AiChatFullscreen, {
    global: {
      stubs: {
        AiChatPanel: true,
        RouterLink: {
          props: ['to'],
          template: '<a :data-to="to.name"><slot /></a>',
        },
      },
    },
  });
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

  it('says why the chat is off in its place, with the way to turn it on', async () => {
    withTeam(false, { chat_missing: 'mcp', can_manage_settings: true });
    const wrapper = mountPage();
    await flushPromises();

    expect(panel(wrapper).exists()).toBe(false);
    expect(replace).not.toHaveBeenCalled();
    expect(markSeen).not.toHaveBeenCalled();
    const off = wrapper.find('[data-test="chat-off"]');
    expect(off.text()).toContain('Helena');
    expect(off.text()).toContain('VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.MCP');
    expect(off.find('[data-to="settings_integrations_mcp"]').exists()).toBe(
      true
    );
  });

  it('shows no settings link to whoever cannot change them', async () => {
    withTeam(false, { chat_missing: 'openai_key' });
    const wrapper = mountPage();
    await flushPromises();

    const off = wrapper.find('[data-test="chat-off"]');
    expect(off.text()).toContain('VIRTUAL_CLINIC.ABOUT.FOOTER_OFF.OPENAI_KEY');
    expect(off.find('a').exists()).toBe(false);
  });

  it('goes back to the Equipe home for a teammate the user cannot see', async () => {
    withTeam(true);
    route.params.persona = 'marketing';
    const wrapper = mountPage();
    await flushPromises();

    expect(wrapper.find('[data-test="chat-off"]').exists()).toBe(false);
    expect(replace).toHaveBeenCalledWith({
      name: 'internal_chat_home',
      params: { accountId: '1' },
    });
  });
});
