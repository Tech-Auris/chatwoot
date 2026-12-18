import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ErpCatalogAPI from 'dashboard/api/erpCatalog';
import ErpItemPicker from '../ErpItemPicker.vue';

vi.mock('dashboard/api/erpCatalog');
const erp = vi.hoisted(() => ({
  categories: ['procedures'],
  superAdmin: false,
}));
vi.mock('dashboard/composables/useErpCatalog', async () => {
  const { computed } = await import('vue');
  return {
    useErpCatalog: () => ({
      erpName: computed(() => 'Sistema X'),
      isConnected: computed(() => true),
      canList: category => erp.categories.includes(category),
      isSuperAdmin: computed(() => erp.superAdmin),
    }),
  };
});

const mountPicker = props =>
  mount(ErpItemPicker, {
    props: { category: 'procedures', ...props },
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'en', missingWarn: false }),
      ],
      directives: { tooltip: {} },
    },
  });

describe('ErpItemPicker', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    erp.categories = ['procedures'];
    erp.superAdmin = false;
  });

  it('searches the ERP by name and links the item picked', async () => {
    vi.useFakeTimers();
    ErpCatalogAPI.search.mockResolvedValue({
      data: { payload: [{ code: '3', name: 'Consulta' }] },
    });
    const wrapper = mountPicker({ code: '', name: '' });

    await wrapper.find('input').setValue('cons');
    vi.advanceTimersByTime(300);
    await flushPromises();

    expect(ErpCatalogAPI.search).toHaveBeenCalledWith('procedures', {
      q: 'cons',
      insurerCode: '',
      refresh: false,
    });
    const item = wrapper
      .findAll('button')
      .find(button => button.text().includes('Consulta'));
    await item.trigger('click');
    vi.useRealTimers();
    expect(wrapper.emitted('update:code')).toEqual([['3']]);
    expect(wrapper.emitted('update:name')).toEqual([['Consulta']]);
  });

  it('shows a saved code the ERP does not have as not found', async () => {
    ErpCatalogAPI.resolve.mockResolvedValue({
      data: { payload: { 99: null } },
    });
    const wrapper = mountPicker({ code: '99', name: '' });
    await flushPromises();

    expect(ErpCatalogAPI.resolve).toHaveBeenCalledWith(
      'procedures',
      ['99'],
      ''
    );
    expect(wrapper.text()).toContain('CLINIC_SETTINGS.ERP_LINK.NOT_FOUND');
  });

  it('keeps the saved name and turns the search off when the ERP is out', async () => {
    ErpCatalogAPI.resolve.mockRejectedValue(new Error('502'));
    const wrapper = mountPicker({ code: '3', name: 'Consulta' });
    await flushPromises();

    expect(wrapper.text()).toContain('Consulta');
    expect(wrapper.text()).toContain('CLINIC_SETTINGS.ERP_LINK.UNAVAILABLE');
    expect(wrapper.text()).not.toContain('CLINIC_SETTINGS.ERP_LINK.NOT_FOUND');
    expect(wrapper.find('input').exists()).toBe(false);
  });

  it('lets only the Auris team type a code for a category the ERP cannot list', async () => {
    erp.categories = [];
    const clinic = mountPicker({ code: '', name: '' });
    expect(clinic.find('input').exists()).toBe(false);
    expect(clinic.text()).toContain('CLINIC_SETTINGS.ERP_LINK.TEAM_ONLY');

    erp.superAdmin = true;
    const team = mountPicker({ code: '', name: '' });
    await team.find('input').setValue('77');
    expect(team.emitted('update:code')).toEqual([['77']]);
  });
});
