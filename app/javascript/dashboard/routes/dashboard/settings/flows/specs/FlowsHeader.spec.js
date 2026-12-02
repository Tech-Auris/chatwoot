import { reactive } from 'vue';
import { mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsHeader from '../components/FlowsHeader.vue';
import { pendingCreate } from '../pendingCreate';

const route = reactive({
  name: 'flows_executions',
  params: { accountId: '1' },
  query: {},
});
const router = { push: vi.fn() };
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => router,
}));

const mountHeader = () =>
  mount(FlowsHeader, {
    global: {
      plugins: [createStore({})],
      directives: { onClickaway: {} },
      stubs: { CustomBrandPolicyWrapper: true },
    },
  });

describe('FlowsHeader', () => {
  beforeEach(() => {
    router.push.mockClear();
    pendingCreate.value = null;
  });

  it('creates a flow from any tab by going to the Fluxos tab', async () => {
    await mountHeader().find('[data-test="flows-new"]').trigger('click');

    expect(pendingCreate.value).toBe('flow');
    expect(router.push).toHaveBeenCalledWith({
      name: 'flows_list',
      params: { accountId: '1' },
    });
  });

  it('opens the Variáveis tab with the new variable dialog', async () => {
    const wrapper = mountHeader();
    await wrapper.find('[data-test="flows-new-menu"]').trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text().trim() === 'New variable')
      .trigger('click');

    expect(pendingCreate.value).toBe('variable');
    expect(router.push).toHaveBeenCalledWith({
      name: 'flows_variables',
      params: { accountId: '1' },
    });
  });

  it('stays on the tab that owns what is created', async () => {
    route.name = 'flows_list';
    await mountHeader().find('[data-test="flows-new"]').trigger('click');

    expect(pendingCreate.value).toBe('flow');
    expect(router.push).not.toHaveBeenCalled();
    route.name = 'flows_executions';
  });
});
