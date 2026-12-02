import { reactive } from 'vue';
import { mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import FlowsHeader from '../components/FlowsHeader.vue';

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
  beforeEach(() => router.push.mockClear());

  it('creates a flow from any tab by going to the Fluxos tab', async () => {
    await mountHeader().find('[data-test="flows-new"]').trigger('click');

    expect(router.push).toHaveBeenCalledWith({
      name: 'flows_list',
      params: { accountId: '1' },
      query: { new: 'flow' },
    });
  });

  it('opens the Variáveis tab with the new variable dialog', async () => {
    const wrapper = mountHeader();
    await wrapper.find('[data-test="flows-new-menu"]').trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text().trim() === 'New variable')
      .trigger('click');

    expect(router.push).toHaveBeenCalledWith({
      name: 'flows_variables',
      params: { accountId: '1' },
      query: { new: 'variable' },
    });
  });
});
