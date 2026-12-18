import { reactive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import Index from '../Index.vue';

const route = reactive({ params: { accountId: '1' }, query: {} });
const router = {
  push: vi.fn(({ query }) => {
    route.query = query;
  }),
};
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => router,
}));

const flow = (id, extra = {}) => ({
  id,
  name: `Fluxo ${String(id).padStart(2, '0')}`,
  status: 'draft',
  trigger: { type: 'manual' },
  nodes_count: 2,
  executions_in_progress_count: 0,
  executions_with_secretary_count: 0,
  updated_at: 1732900000 + id,
  folder_id: null,
  ...extra,
});

const mountIndex = ({ flows, folders }) => {
  const store = createStore({
    modules: {
      flows: {
        namespaced: true,
        getters: {
          getFlows: () => flows,
          getFolders: () => folders,
          getUIFlags: () => ({}),
        },
        actions: { get: () => {}, getFolders: () => {} },
      },
      inboxes: {
        namespaced: true,
        getters: { getInboxes: () => [] },
        actions: { get: () => {} },
      },
    },
  });
  return mount(Index, {
    global: {
      plugins: [store],
      directives: { onClickaway: {}, tooltip: {} },
      stubs: { NewFlowDialog: true, CustomBrandPolicyWrapper: true },
    },
  });
};

describe('Flows list', () => {
  beforeEach(() => {
    route.query = {};
  });

  it('shows the folders first, opens one and walks back through the breadcrumb', async () => {
    const wrapper = mountIndex({
      flows: [flow(1), flow(2, { folder_id: 7 })],
      folders: [{ id: 7, name: 'Marketing', parent_id: null }],
    });
    await flushPromises();

    // Same number of headers and cells, without Blocos/Em andamento.
    expect(wrapper.findAll('thead th')).toHaveLength(6);
    expect(wrapper.findAll('tbody tr')[1].findAll('td')).toHaveLength(6);
    const rows = wrapper.findAll('tbody tr');
    expect(rows).toHaveLength(2);
    expect(rows[0].text()).toContain('Marketing');
    expect(rows[0].text()).toContain('1 item');
    expect(rows[1].text()).toContain('Fluxo 01');

    await rows[0].find('button').trigger('click');
    expect(router.push).toHaveBeenLastCalledWith({ query: { folder: 7 } });
    await flushPromises();
    expect(wrapper.find('tbody').text()).toContain('Fluxo 02');
    expect(wrapper.find('tbody').text()).not.toContain('Fluxo 01');

    const crumbs = wrapper.findAll('[data-test="flows-breadcrumb"] button');
    expect(crumbs.map(crumb => crumb.text())).toEqual(['Flows', 'Marketing']);
    await crumbs[0].trigger('click');
    expect(router.push).toHaveBeenLastCalledWith({
      query: { folder: undefined },
    });
  });

  it('filters by a tag clicked on a row, across folders, folders hidden', async () => {
    const wrapper = mountIndex({
      flows: [
        flow(1, { tags: ['marketing'] }),
        flow(2, { folder_id: 7, tags: ['marketing'] }),
        flow(3),
      ],
      folders: [{ id: 7, name: 'Pasta', parent_id: null }],
    });
    await flushPromises();

    await wrapper
      .find('button[title="Filter by the marketing tag"]')
      .trigger('click');
    const names = wrapper.findAll('tbody tr').map(row => row.text());
    expect(names).toHaveLength(2);
    expect(names.join()).toContain('Fluxo 01');
    expect(names.join()).toContain('Fluxo 02');
    expect(names.join()).not.toContain('Pasta');
  });

  it('archives instead of deleting, and shows the archived only with the filter', async () => {
    const wrapper = mountIndex({
      flows: [flow(1), flow(2, { archived_at: 1732900500, status: 'paused' })],
      folders: [],
    });
    await flushPromises();
    const menus = () =>
      Object.fromEntries(
        wrapper
          .findAllComponents({ name: 'FlowRow' })
          .map(row => [
            row.props('flow').id,
            row.vm.$.setupState.menuItems.map(item => item.action),
          ])
      );
    expect(Object.keys(menus())).toEqual(['1']);
    expect(menus()[1]).toContain('archive');
    expect(menus()[1]).not.toContain('delete');

    await wrapper
      .findComponent({ name: 'FlowFiltersPopover' })
      .vm.$emit('update:archived', true);
    await flushPromises();
    expect(menus()[2]).toEqual(['unarchive', 'export', 'delete']);
    expect(wrapper.find('[data-test="archived-badge"]').exists()).toBe(true);
  });

  it('marks a flow the system paused as a possible loop', async () => {
    const flows = [
      flow(1, { status: 'paused', auto_paused_reason: 'loop_suspected' }),
      flow(2, { status: 'paused' }),
    ];
    const wrapper = mountIndex({ flows, folders: [] });
    await flushPromises();

    const badges = wrapper.findAll('[data-test="auto-paused-badge"]');
    expect(badges).toHaveLength(1);
    expect(badges[0].text()).toBe('Paused automatically: possible loop');
  });

  it('pages the list 20 at a time', async () => {
    const flows = Array.from({ length: 25 }, (_, index) => flow(index + 1));
    const wrapper = mountIndex({ flows, folders: [] });
    await flushPromises();

    expect(wrapper.findAll('tbody tr')).toHaveLength(20);
    wrapper
      .findComponent({ name: 'PaginationFooter' })
      .vm.$emit('update:currentPage', 2);
    await flushPromises();
    expect(wrapper.findAll('tbody tr')).toHaveLength(5);
  });
});
