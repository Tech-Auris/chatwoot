import { defineComponent } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ClinicSetupAPI from 'dashboard/api/clinicSetup';
import GuidedSetup from '../GuidedSetup.vue';
import { useGuidedSetup } from '../useGuidedSetup';

vi.mock('dashboard/api/clinicSetup');
vi.mock('dashboard/api/clinicUnits');
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: vi.fn() }) }));
vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useMapGetter: () => ref(() => ({ name: 'Renove' })),
  };
});

global.ResizeObserver = vi.fn(() => ({
  observe: vi.fn(),
  disconnect: vi.fn(),
}));

const i18n = createI18n({ legacy: false, locale: 'en', missingWarn: false });

describe('GuidedSetup', () => {
  it('renders the shell on Clínica, then the units list and a unit form', async () => {
    ClinicSetupAPI.show.mockResolvedValue({
      data: {
        payload: {
          clinic: { name: 'Renove', email: '', responsible: '', whatsapp: '' },
          plan: { units: 2, professionals: 1 },
          counts: {
            insurers: 0,
            price_tables: 0,
            procedures: 0,
            professionals: 0,
            private_only: false,
          },
          onboarding_completed_at: null,
          units: [],
        },
      },
    });
    const wrapper = mount(GuidedSetup, {
      attachTo: document.body,
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
        directives: { tooltip: {} },
        stubs: { Teleport: true, FieldHelp: true },
      },
    });
    await flushPromises();

    const text = () => document.body.textContent;
    expect(text()).toContain('GUIDED_SETUP.HERO.TITLE');
    expect(text()).toContain('GUIDED_SETUP.CLINIC_FORM.EMAIL');
    expect(text()).toContain('GUIDED_SETUP.BLOCKS.CLINIC.MISSING');

    let wizard;
    mount(
      defineComponent({
        setup() {
          wizard = useGuidedSetup();
          return () => null;
        },
      }),
      { global: { plugins: [i18n] } }
    );
    wizard.goTo('units');
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.UNITS_LIST.NOT_REGISTERED');

    wizard.openUnit(1);
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.UNIT_FORM.TITLE_FALLBACK');
    expect(text()).toContain('GUIDED_SETUP.FOOTER.SAVE_UNIT');
    expect(text()).toContain('GUIDED_SETUP.UNIT_FORM.QUICK_FILL');
    wrapper.unmount();
  });
});
