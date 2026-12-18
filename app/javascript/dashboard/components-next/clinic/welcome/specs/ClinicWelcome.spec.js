import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { ref } from 'vue';

const push = vi.hoisted(() => vi.fn());
const updateUISettings = vi.hoisted(() => vi.fn());
const state = vi.hoisted(() => ({}));

vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRouter: () => ({ push }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: getter =>
    ({
      getCurrentAccountId: { value: 1 },
      'globalConfig/get': {
        value: { logo: '/logo.svg', logoDark: '/logo_dark.svg' },
      },
    })[getter],
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: state.uiSettings, updateUISettings }),
}));
vi.mock('dashboard/composables/useClinicReadiness', () => ({
  useClinicReadiness: () => ({
    readiness: state.readiness,
    isAvailable: state.isAvailable,
  }),
}));

const mountWelcome = async ({
  score = 72,
  isAvailable = true,
  uiSettings = {},
} = {}) => {
  state.readiness = ref({ score });
  state.isAvailable = ref(isAvailable);
  state.uiSettings = ref(uiSettings);
  vi.resetModules();
  const { default: ClinicWelcome } = await import('../ClinicWelcome.vue');
  return mount(ClinicWelcome, {
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'en', missingWarn: false }),
      ],
    },
  });
};

const clickButton = (wrapper, label) =>
  wrapper
    .findAll('button')
    .find(button => button.text() === label)
    .trigger('click');

const goToLastSlide = async (wrapper, total) => {
  await clickButton(wrapper, 'CLINIC_WELCOME.COVER.START');
  for (let i = 1; i < total; i += 1) {
    // eslint-disable-next-line no-await-in-loop
    await clickButton(wrapper, 'CLINIC_WELCOME.NEXT');
  }
};

describe('ClinicWelcome', () => {
  beforeEach(() => {
    sessionStorage.clear();
    push.mockClear();
    updateUISettings.mockClear();
  });

  it('opens on the cover for a user who has not seen it', async () => {
    const wrapper = await mountWelcome();
    expect(wrapper.text()).toContain('CLINIC_WELCOME.COVER.TITLE_1');
  });

  it('stays hidden once seen or outside migrated accounts', async () => {
    expect(
      (
        await mountWelcome({ uiSettings: { clinic_welcome_seen_at: 'x' } })
      ).html()
    ).not.toContain('CLINIC_WELCOME');
    expect((await mountWelcome({ isAvailable: false })).html()).not.toContain(
      'CLINIC_WELCOME'
    );
  });

  it('ends on the guided setup slide while the readiness is below 100', async () => {
    const wrapper = await mountWelcome({ score: 72 });
    await goToLastSlide(wrapper, 7);

    expect(wrapper.text()).toContain('CLINIC_WELCOME.SLIDES.GUIDED.TITLE');
    await clickButton(wrapper, 'CLINIC_WELCOME.START_GUIDED');

    expect(updateUISettings).toHaveBeenCalledWith({
      clinic_welcome_seen_at: expect.any(String),
    });
    expect(push).toHaveBeenCalledWith({
      name: 'clinic_overview_index',
      params: { accountId: 1 },
      query: { guided: '1' },
    });
    expect(wrapper.html()).not.toContain('CLINIC_WELCOME');
  });

  it('finishes after 6 slides when the clinic is complete', async () => {
    const wrapper = await mountWelcome({ score: 100 });
    await goToLastSlide(wrapper, 6);

    expect(wrapper.text()).not.toContain('CLINIC_WELCOME.START_GUIDED');
    await clickButton(wrapper, 'CLINIC_WELCOME.FINISH');
    expect(push).toHaveBeenCalledWith(
      expect.objectContaining({ name: 'clinic_overview_index', query: {} })
    );
  });

  it('skips, stamps the user and does not open again in the session', async () => {
    const wrapper = await mountWelcome();
    await clickButton(wrapper, 'CLINIC_WELCOME.COVER.START');
    await clickButton(wrapper, 'CLINIC_WELCOME.SKIP');

    expect(updateUISettings).toHaveBeenCalled();
    expect(sessionStorage.getItem('auris:bem-vindo:dispensada')).toBe('1');
    expect((await mountWelcome()).html()).not.toContain('CLINIC_WELCOME');
  });
});
