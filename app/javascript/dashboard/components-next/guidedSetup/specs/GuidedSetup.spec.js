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
          onboarding_completed_at: null,
          units: [],
        },
      },
    });
    ClinicSetupAPI.catalog.mockResolvedValue({ data: { payload: {} } });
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

    wizard.goTo('insurers');
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.PARTICULAR.QUESTION');
    await wizard.advance();
    await flushPromises();
    expect(wizard.state.current).toBe('insurers');
    expect(text()).toContain('GUIDED_SETUP.INSURERS_STEP.QUESTION');
    wizard.back();
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.PARTICULAR.QUESTION');

    wizard.goTo('procedures');
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.PROCEDURES_STEP.NONE');
    expect(text()).toContain('GUIDED_SETUP.BLOCKS.PROCEDURES.MISSING');

    wizard.goTo('professionals');
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.PROFESSIONALS_STEP.NEW');
    expect(text()).toContain('GUIDED_SETUP.PROFESSIONALS_STEP.REGISTER_FIRST');

    wizard.goTo('review');
    await flushPromises();
    expect(text()).toContain('GUIDED_SETUP.REVIEW.PRIVATE_ONLY');
    expect(text()).toContain('GUIDED_SETUP.FOOTER.FINISH');
    wrapper.unmount();
  });
});
