import { describe, it, expect, vi, beforeEach } from 'vitest';
import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import TeamSidebar from '../components/team/TeamSidebar.vue';
import { activity, applyActivity } from '../activityStore';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, vars) => (vars ? `${key} ${JSON.stringify(vars)}` : key),
  }),
}));
const push = vi.fn();
const route = { name: 'internal_chat_home', params: { accountId: '1' } };
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push }),
}));

const now = Math.floor(Date.now() / 1000);
const uiSettings = ref({});
const updateUISettings = vi.fn(settings => {
  uiSettings.value = { ...uiSettings.value, ...settings };
});
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings, updateUISettings }),
}));

const dispatch = vi.fn(() => Promise.resolve({ id: 77, channel_type: 'dm' }));
const getters = {
  'internalChat/getChannels': [
    {
      id: 60,
      channel_type: 'public_channel',
      name: 'recepcao',
      unread_count: 3,
      last_message: { sender_name: 'Ana', preview: 'oi', created_at: now },
    },
  ],
  'internalChat/drafts/getDrafts': [],
  getCurrentRole: 'administrator',
};
const mapGetters = {
  'agents/getNonInternalAgents': [
    { id: 1, name: 'Eu' },
    { id: 2, name: 'Ana Teste', title: 'Recepção' },
  ],
  getCurrentUserID: 1,
  'virtualClinic/getAlertCounts': {},
};
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch, getters }),
  useMapGetter: key => ref(mapGetters[key]),
}));

const aiTeam = {
  manages_team: true,
  locks: { clinic_agents: true },
  members: [
    {
      persona: 'secretary',
      name: 'Clara',
      title: 'Recepção',
      chat_access: true,
      chat_enabled: true,
      unread_count: 0,
      last_message: { preview: '3 faltas hoje.', created_at: now - 60 },
    },
  ],
};
vi.mock('../composables/useVirtualClinicConfig', () => ({
  useVirtualClinicConfig: () => ({
    configs: { value: { 1: aiTeam } },
    load: vi.fn(),
  }),
}));
vi.mock('dashboard/api/virtualClinic', () => ({
  default: { readThread: vi.fn(() => Promise.resolve()) },
}));
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face: () => '' }),
}));

const mountSidebar = () =>
  mount(TeamSidebar, {
    global: {
      stubs: {
        TabBar: {
          props: ['tabs'],
          emits: ['tabChanged'],
          template:
            '<div class="tabs"><button v-for="tab in tabs" :key="tab.key" :data-tab="tab.key" @click="$emit(\'tabChanged\', tab)">{{ tab.label }}</button></div>',
        },
        Avatar: { props: ['name'], template: '<span>{{ name }}</span>' },
        Button: {
          emits: ['click'],
          template: '<button @click="$emit(\'click\')" />',
        },
        Icon: true,
        CreateChannelModal: true,
        CreateDMModal: true,
        PlanLock: { template: '<div data-test="plan-lock" />' },
        AgentsHub: {
          props: ['initialTab'],
          template: '<div data-test="agents-hub" :data-tab="initialTab" />',
        },
      },
    },
  });

const rows = wrapper => wrapper.findAll('[data-test^="team-item-"]');

describe('TeamSidebar', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    uiSettings.value = {};
  });

  it('lists agents, people and channels with job, IA tag, last message and unread', () => {
    const wrapper = mountSidebar();

    const clara = wrapper.find('[data-test="team-item-agent-secretary"]');
    expect(clara.text()).toContain('Clara');
    expect(clara.text()).toContain('Recepção');
    expect(clara.text()).toContain('VIRTUAL_CLINIC.TEAM.AI');
    expect(clara.text()).toContain('3 faltas hoje.');
    const channel = wrapper.find('[data-test="team-item-channel-60"]');
    expect(channel.text()).toContain('#recepcao');
    expect(channel.text()).toContain('Ana: oi');
    expect(channel.text()).toContain('3');
    const ana = wrapper.find('[data-test="team-item-person-2"]');
    expect(ana.text()).not.toContain('VIRTUAL_CLINIC.TEAM.AI');
  });

  it('shows only what has unread messages on the Não lidas tab, and saves the tab', async () => {
    const wrapper = mountSidebar();
    await wrapper.find('[data-tab="unread"]').trigger('click');

    expect(updateUISettings).toHaveBeenCalledWith({
      auris_agents_list_tab: 'unread',
    });
    await flushPromises();
    expect(rows(wrapper).map(row => row.attributes('data-test'))).toEqual([
      'team-item-channel-60',
    ]);
  });

  it('searches by name and job', async () => {
    const wrapper = mountSidebar();
    await wrapper.find('[data-test="team-search"]').setValue('recep');

    expect(rows(wrapper).map(row => row.attributes('data-test'))).toEqual([
      'team-item-channel-60',
      'team-item-agent-secretary',
      'team-item-person-2',
    ]);
  });

  it('opens the chat beside the list even when it is off', async () => {
    aiTeam.members[0].chat_enabled = false;
    const wrapper = mountSidebar();
    await wrapper
      .find('[data-test="team-item-agent-secretary"]')
      .trigger('click');
    aiTeam.members[0].chat_enabled = true;

    expect(push).toHaveBeenCalledWith({
      name: 'internal_chat_ai',
      params: { accountId: '1', persona: 'secretary' },
    });
  });

  it('opens the chat of an agent, and creates the direct message of a person', async () => {
    const wrapper = mountSidebar();
    await wrapper
      .find('[data-test="team-item-agent-secretary"]')
      .trigger('click');
    expect(push).toHaveBeenCalledWith({
      name: 'internal_chat_ai',
      params: { accountId: '1', persona: 'secretary' },
    });

    await wrapper.find('[data-test="team-item-person-2"]').trigger('click');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('internalChat/create', {
      channel: { channel_type: 'dm' },
      member_ids: [2],
    });
    expect(push).toHaveBeenLastCalledWith({
      name: 'internal_chat_dm',
      params: { accountId: '1', channelId: 77 },
    });
  });

  it('shows "Novo agente" with a padlock on Free and invites to the Padrão plan', async () => {
    const wrapper = mountSidebar();
    await wrapper
      .find('button[title="VIRTUAL_CLINIC.TEAM.NEW.TITLE"]')
      .trigger('click');
    const newAgent = wrapper.find('[data-test="new-agent"]');

    expect(newAgent.attributes('data-locked')).toBe('true');
    await newAgent.trigger('click');
    expect(wrapper.find('[data-test="plan-lock"]').exists()).toBe(true);
    expect(push).not.toHaveBeenCalled();
  });

  it('opens "Novo agente" right here, without going to the map', async () => {
    aiTeam.locks.clinic_agents = false;
    const wrapper = mountSidebar();
    await wrapper
      .find('button[title="VIRTUAL_CLINIC.TEAM.NEW.TITLE"]')
      .trigger('click');
    await wrapper.find('[data-test="new-agent"]').trigger('click');
    aiTeam.locks.clinic_agents = true;

    const hub = wrapper.find('[data-test="agents-hub"]');
    expect(hub.attributes('data-tab')).toBe('agents');
    expect(push).not.toHaveBeenCalled();
  });

  it('shows "trabalhando…" for an agent at work instead of the last message', async () => {
    const wrapper = mountSidebar();
    applyActivity({
      run_id: 9,
      conversation: { type: 'ai_thread', id: 3 },
      step_id: 'a',
      agent_key: 'secretary',
      state: 'tool',
      label_key: 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE',
      started_at: 1,
    });
    await wrapper.vm.$nextTick();

    const clara = wrapper.find('[data-test="team-item-agent-secretary"]');
    expect(clara.find('[data-test="working"]').exists()).toBe(true);
    expect(clara.text()).not.toContain('3 faltas hoje.');
    delete activity.runs[9];
  });

  it('goes to the Clínica Virtual map from the switch', async () => {
    const wrapper = mountSidebar();
    await wrapper.find('[data-tab="map"]').trigger('click');

    expect(push).toHaveBeenCalledWith({
      name: 'virtual_clinic_index',
      params: { accountId: '1' },
    });
  });
});
