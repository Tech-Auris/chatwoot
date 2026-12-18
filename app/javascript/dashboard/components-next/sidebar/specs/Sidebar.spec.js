import { shallowMount } from '@vue/test-utils';
import { computed } from 'vue';
import Sidebar from '../Sidebar.vue';

const account = { id: 1, automations_retired: false };
let currentRole = 'administrator';

// The getters the sidebar reads, by name; the rest answer nothing.
const GETTERS = {
  getCurrentAccountId: () => 1,
  getCurrentRole: () => currentRole,
  'accounts/getAccount': () => () => account,
  'accounts/isFeatureEnabledonAccount': () => () => true,
  'inboxes/getInboxes': () => [],
  'labels/getLabelsOnSidebar': () => [],
  'dashboardApps/getAppsOnSidebar': () => [],
  'teams/getMyTeams': () => [],
  'customViews/getContactCustomViews': () => [],
  'customViews/getConversationCustomViews': () => [],
  'conversationUnreadCounts/getInboxCount': () => () => 0,
  'conversationUnreadCounts/getLabelCount': () => () => 0,
  'conversationUnreadCounts/getTeamCount': () => () => 0,
  'sidebarSortPreferences/getSectionSort': () => () => null,
};

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => computed(() => GETTERS[key]?.()),
  useStoreGetters: () =>
    new Proxy({}, { get: (_, key) => computed(() => GETTERS[key]?.()) }),
  useStore: () => ({ dispatch: vi.fn(() => Promise.resolve()), getters: {} }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: computed(() => ({})),
    updateUISettings: vi.fn(),
  }),
}));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRouter: () => ({
    push: vi.fn(),
    resolve: to => ({ path: `/${to.name}` }),
  }),
  useRoute: () => ({
    name: 'home',
    path: '/home',
    params: { accountId: '1' },
    meta: {},
  }),
}));
vi.mock('vuex', async importOriginal => ({
  ...(await importOriginal()),
  useStore: () => ({ dispatch: vi.fn(() => Promise.resolve()), getters: {} }),
}));
vi.mock('dashboard/components-next/feedback/useTicketApproval', () => ({
  useTicketApproval: () => ({
    canApprove: computed(() => false),
    approvalRequired: computed(() => false),
  }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: name => ({ name }),
    isOnChatwootCloud: computed(() => false),
  }),
}));

const mountSidebar = () =>
  shallowMount(Sidebar, {
    global: {
      stubs: {
        SidebarGroup: { props: ['children'], template: '<div />' },
        SidebarPanel: {
          props: ['name', 'label', 'children'],
          template:
            '<section data-test-id="sidebar-panel">{{ label }}</section>',
        },
        RouterLink: { template: '<a><slot /></a>' },
      },
    },
  });

const managementItems = wrapper =>
  wrapper.vm.$.setupState.menuItems.find(item => item.name === 'Management')
    .children;

const settingsItemNames = wrapper =>
  wrapper.vm.$.setupState.menuItems
    .find(item => item.name === 'Settings')
    .children.map(child => child.name);

describe('Sidebar', () => {
  it('lists the Automations while the account still has standalone rules', () => {
    account.automations_retired = false;
    const wrapper = mountSidebar();

    expect(settingsItemNames(wrapper)).toContain('Settings Automation');
    expect(settingsItemNames(wrapper)).toContain('Settings Flows');
  });

  it('hides the Automations once they are retired into Flows', () => {
    account.automations_retired = true;
    const wrapper = mountSidebar();

    expect(settingsItemNames(wrapper)).not.toContain('Settings Automation');
    expect(settingsItemNames(wrapper)).toContain('Settings Flows');
  });

  it('shows the Prontuário Auris screens with a padlock on the Free plan', () => {
    account.erp_enabled = false;
    const locked = managementItems(mountSidebar()).filter(item => item.locked);

    expect(locked.map(item => item.name)).toEqual([
      'Management Medical Record',
      'Management Proposals',
      'Management Financial',
    ]);
  });

  it('opens the Prontuário Auris screens on the Padrão plan', () => {
    account.erp_enabled = true;
    const items = managementItems(mountSidebar());
    const names = items.map(item => item.name);

    expect(
      items.find(item => item.name === 'Management Medical Record').locked
    ).toBe(false);
    expect(
      items.find(item => item.name === 'Management Proposals').locked
    ).toBe(false);
    expect(
      items.find(item => item.name === 'Management Financial').locked
    ).toBe(false);
    expect(names).toContain('Management Patients');
  });

  it('gives a professional login only Minha agenda, Meus pacientes and Meu perfil', () => {
    currentRole = 'professional';
    const names = mountSidebar().vm.$.setupState.menuItems.map(
      item => item.name
    );
    currentRole = 'administrator';

    expect(names).toEqual(['My Agenda', 'My Patients', 'My Profile']);
  });

  it('hides search and new conversation from a professional login', () => {
    currentRole = 'professional';
    const wrapper = mountSidebar();
    currentRole = 'administrator';

    expect(
      wrapper.findComponent({ name: 'ComposeConversation' }).exists()
    ).toBe(false);
  });

  it('shows search to the team', () => {
    const wrapper = mountSidebar();

    expect(
      wrapper.findComponent({ name: 'ComposeConversation' }).exists()
    ).toBe(true);
  });

  it('opens the panel with the items of the theme of the current route', () => {
    const wrapper = mountSidebar();

    expect(wrapper.vm.$.setupState.activeGroup.name).toBe('Conversation');
    expect(wrapper.find('[data-test-id="sidebar-panel"]').exists()).toBe(true);
  });

  it('keeps Settings at the foot of the rail', () => {
    const wrapper = mountSidebar();
    const { railItems, footerItems } = wrapper.vm.$.setupState;

    expect(footerItems.map(item => item.name)).toEqual(['Settings']);
    expect(railItems.map(item => item.name)).not.toContain('Settings');
  });
});
