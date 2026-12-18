import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ClinicReadinessAPI from 'dashboard/api/clinicReadiness';
import Index from '../Index.vue';

const push = vi.hoisted(() => vi.fn());
vi.mock('dashboard/api/clinicReadiness');
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ query: {} }),
  useRouter: () => ({ push }),
}));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useMapGetter: getter =>
      ({
        getCurrentAccountId: ref(1),
        getCurrentRole: ref('administrator'),
        'accounts/getAccount': ref(() => ({
          name: 'Clínica Renove',
          internal_onboarding_migrated: true,
        })),
      })[getter],
  };
});

const readiness = {
  score: 40,
  raw_score: 73,
  locked: true,
  band: 'red',
  pending_count: 1,
  essential_progress: { done: 3, total: 4 },
  essentials: [
    { key: 'identity', done: true, item: 'identity' },
    { key: 'professional', done: false, item: 'professionals' },
  ],
  items: [
    {
      key: 'professionals',
      layer: 'operational',
      done: false,
      percent: 0,
      detail: { total: 2, missing: 2 },
    },
    { key: 'units', layer: 'essential', done: true, percent: 100, detail: {} },
  ],
  units: [],
  plan_usage: [{ key: 'units', used: 1, limit: 1 }],
  tools: [{ key: 'agenda_agent', name: 'Agenda' }],
  languages: ['pt-BR'],
  recent_changes: [],
};

describe('Clinic overview', () => {
  it('shows the locked readiness and opens the settings tab of a missing essential', async () => {
    ClinicReadinessAPI.show.mockResolvedValue({ data: { payload: readiness } });

    const wrapper = mount(Index, {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
        directives: { tooltip: {} },
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header" /><slot name="body" /></div>',
          },
          BaseSettingsHeader: { template: '<div />' },
        },
      },
    });
    await flushPromises();

    const text = wrapper.text();
    expect(text).toContain('40%');
    expect(text).toContain('CLINIC_OVERVIEW.READINESS.LOCKED_TITLE');
    expect(text).toContain('CLINIC_OVERVIEW.ESSENTIAL_CARD.TITLE');
    expect(text).not.toContain('CLINIC_OVERVIEW.CHANGES.TITLE');

    await wrapper
      .findAll('button')
      .find(button =>
        button.text().includes('CLINIC_OVERVIEW.ESSENTIALS.PROFESSIONAL')
      )
      .trigger('click');
    expect(push).toHaveBeenCalledWith({
      name: 'clinic_settings_index',
      params: { accountId: 1 },
      query: { tab: 'PROFESSIONALS' },
    });
  });
});
