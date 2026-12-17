import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ErpLinkSummary from '../ErpLinkSummary.vue';
import { erpLinkCount } from 'dashboard/composables/useErpCatalog';

const erp = vi.hoisted(() => ({ connected: true }));
vi.mock('dashboard/composables/useErpCatalog', async importOriginal => {
  const { computed } = await import('vue');
  return {
    ...(await importOriginal()),
    useErpCatalog: () => ({
      erpName: computed(() => 'Sistema X'),
      isConnected: computed(() => erp.connected),
    }),
  };
});

const i18n = createI18n({
  legacy: false,
  locale: 'en',
  messages: {
    en: {
      CLINIC_SETTINGS: {
        ERP_LINK: {
          SUMMARY: 'Linked to {erp}: {linked} of {total}',
          SUMMARY_GROUPS: 'Linked to {erp}: {groups}',
          SUMMARY_GROUP: '{label}: {linked} of {total}',
          UNLINKED_FILTER: 'Not linked',
        },
      },
    },
  },
});
const mountSummary = groups =>
  mount(ErpLinkSummary, {
    props: { groups },
    global: { plugins: [i18n] },
  });

describe('ErpLinkSummary', () => {
  it('counts the active records with a code', () => {
    expect(
      erpLinkCount([
        { integration_code: '3' },
        { integration_code: '' },
        { integration_code: '4', active: false },
      ])
    ).toEqual({ linked: 1, total: 2 });
  });

  it('shows X of Y and the two counts of insurers and plans', () => {
    erp.connected = true;
    const records = [{ integration_code: '3' }, { integration_code: null }];

    expect(mountSummary([{ records }]).text()).toContain(
      'Linked to Sistema X: 1 of 2'
    );
    expect(
      mountSummary([
        { label: 'Insurers', records },
        { label: 'Plans', records: [{ integration_code: '9' }] },
      ]).text()
    ).toContain('Linked to Sistema X: Insurers: 1 of 2 · Plans: 1 of 1');
  });

  it('turns the "not linked" filter on', async () => {
    erp.connected = true;
    const wrapper = mountSummary([{ records: [] }]);

    await wrapper.find('button').trigger('click');

    expect(wrapper.emitted('update:modelValue')).toEqual([[true]]);
  });

  it('hides without an ERP connected', () => {
    erp.connected = false;

    expect(mountSummary([{ records: [] }]).html()).toBe('<!--v-if-->');
  });
});
