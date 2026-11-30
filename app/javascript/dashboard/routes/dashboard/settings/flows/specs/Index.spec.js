import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsIndex from '../Index.vue';

vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ params: { accountId: '1' } }),
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const REPORT = {
  migrated: [{ rule_id: 1, flow_id: 7, name: 'Boas-vindas' }],
  skipped: [{ rule_id: 2, name: 'Antiga', reason: 'Conditions not supported' }],
};

const dialogOpen = vi.fn();
const dialogClose = vi.fn();

const buildStore = ({ automationsToMigrate }) => {
  const flowsActions = {
    get: vi.fn(),
    migrateAutomations: vi.fn(() => Promise.resolve(REPORT)),
  };
  const accountsActions = { get: vi.fn() };
  const store = createStore({
    modules: {
      flows: {
        namespaced: true,
        getters: {
          getFlows: () => [],
          getUIFlags: () => ({ isFetching: false }),
          getAutomationsToMigrate: () => automationsToMigrate,
        },
        actions: flowsActions,
      },
      inboxes: {
        namespaced: true,
        getters: { getInboxes: () => [] },
        actions: { get: vi.fn() },
      },
      accounts: { namespaced: true, actions: accountsActions },
    },
  });
  return { store, flowsActions, accountsActions };
};

const mountIndex = automationsToMigrate => {
  const { store, flowsActions, accountsActions } = buildStore({
    automationsToMigrate,
  });
  const wrapper = mount(FlowsIndex, {
    global: {
      plugins: [store],
      stubs: {
        BaseSettingsHeader: { template: '<div />' },
        NewFlowDialog: { template: '<div />' },
        Dialog: {
          name: 'Dialog',
          props: ['title'],
          template: '<div><slot /></div>',
          methods: { open: dialogOpen, close: dialogClose },
        },
      },
    },
  });
  return { wrapper, flowsActions, accountsActions };
};

const dialogTitled = (wrapper, title) =>
  wrapper
    .findAllComponents({ name: 'Dialog' })
    .find(dialog => dialog.props('title') === title);

describe('Flows list', () => {
  beforeEach(() => vi.clearAllMocks());

  it('invites to bring the automations when some are left', () => {
    const { wrapper } = mountIndex(3);
    const banner = wrapper.find('[data-test="migrate-automations-banner"]');

    expect(banner.text()).toContain('You have 3 automations');
    expect(banner.text()).toContain('Bring automations');
  });

  it('hides the banner when there is nothing to migrate', () => {
    const { wrapper } = mountIndex(0);

    expect(
      wrapper.find('[data-test="migrate-automations-banner"]').exists()
    ).toBe(false);
  });

  it('confirms, migrates and shows the report', async () => {
    const { wrapper, flowsActions, accountsActions } = mountIndex(2);

    await wrapper
      .find('[data-test="migrate-automations-banner"] button')
      .trigger('click');
    expect(dialogOpen).toHaveBeenCalledTimes(1);

    dialogTitled(wrapper, 'Bring the automations into Flows?').vm.$emit(
      'confirm'
    );
    await flushPromises();

    expect(flowsActions.migrateAutomations).toHaveBeenCalled();
    expect(accountsActions.get).toHaveBeenCalled();
    expect(dialogOpen).toHaveBeenCalledTimes(2);
    const report = wrapper.find('[data-test="migration-report"]').text();
    expect(report).toContain('Boas-vindas');
    expect(report).toContain('Antiga: Conditions not supported');
  });
});
