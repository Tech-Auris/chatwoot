import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ClinicReadinessAPI from 'dashboard/api/clinicReadiness';
import Index from '../Index.vue';

const { push, replace, route } = vi.hoisted(() => ({
  push: vi.fn(),
  replace: vi.fn(),
  route: { query: {} },
}));
vi.mock('dashboard/api/clinicReadiness');
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => ({ push, replace }),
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
      block: 'professionals',
      layer: 'operational',
      done: false,
      percent: 0,
      detail: { total: 2, missing: 2 },
    },
    {
      key: 'units',
      block: 'units',
      layer: 'essential',
      done: true,
      percent: 100,
      detail: {},
    },
    {
      key: 'zip_code',
      block: null,
      layer: 'enrichment',
      done: false,
      percent: 0,
      detail: {},
    },
  ],
  units: [],
  plan_usage: [{ key: 'units', used: 1, limit: 1 }],
  tools: [{ key: 'agenda_agent', name: 'Agenda' }],
  languages: ['pt-BR'],
  recent_changes: [],
};

const mountOverview = async () => {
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
        BaseSettingsHeader: { template: '<div><slot name="actions" /></div>' },
        Dialog: { template: '<div />', methods: { open() {}, close() {} } },
        GuidedSetup: {
          props: ['initialBlock'],
          template: '<div data-test="guided-setup">{{ initialBlock }}</div>',
        },
      },
    },
  });
  await flushPromises();
  return wrapper;
};

const clickButton = (wrapper, text) =>
  wrapper
    .findAll('button')
    .find(button => button.text().includes(text))
    .trigger('click');

describe('Clinic overview', () => {
  beforeEach(() => {
    push.mockClear();
    replace.mockClear();
    route.query = {};
  });

  it('shows the locked readiness and opens the guided setup on the block of a missing essential', async () => {
    const wrapper = await mountOverview();

    const text = wrapper.text();
    expect(text).toContain('40%');
    expect(text).toContain('CLINIC_OVERVIEW.READINESS.LOCKED_TITLE');
    expect(text).toContain('CLINIC_OVERVIEW.ESSENTIAL_CARD.TITLE');
    expect(text).not.toContain('CLINIC_OVERVIEW.CHANGES.TITLE');
    expect(wrapper.find('[data-tour="validar-tudo"]').exists()).toBe(true);

    await clickButton(wrapper, 'CLINIC_OVERVIEW.ESSENTIALS.PROFESSIONAL');
    expect(wrapper.find('[data-test="guided-setup"]').text()).toBe(
      'professionals'
    );
    expect(push).not.toHaveBeenCalled();
  });

  it('opens the settings tab of an item outside the guided setup', async () => {
    const wrapper = await mountOverview();
    wrapper.vm.$.setupState.open({ item: 'zip_code' });

    expect(push).toHaveBeenCalledWith({
      name: 'clinic_settings_index',
      params: { accountId: 1 },
      query: { tab: 'INFO' },
    });
  });

  it('opens the guided setup from ?guided=1 and clears the query', async () => {
    route.query = { guided: '1', tab: 'x' };
    const wrapper = await mountOverview();

    expect(replace).toHaveBeenCalledWith({ query: { tab: 'x' } });
    expect(wrapper.find('[data-test="guided-setup"]').exists()).toBe(true);
  });

  it('opens the block of the item asked for in ?abrirBloco', async () => {
    route.query = { abrirBloco: 'professionals' };
    const wrapper = await mountOverview();

    expect(wrapper.find('[data-test="guided-setup"]').text()).toBe(
      'professionals'
    );
  });

  it('hides the header button once the guided setup was completed', async () => {
    readiness.onboarding_completed = true;
    const wrapper = await mountOverview();
    readiness.onboarding_completed = false;

    expect(wrapper.find('[data-tour="validar-tudo"]').exists()).toBe(false);
  });
});
