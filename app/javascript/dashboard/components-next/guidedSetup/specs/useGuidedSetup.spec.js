import { defineComponent } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ClinicSetupAPI from 'dashboard/api/clinicSetup';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import { useGuidedSetup } from '../useGuidedSetup';
import { applyHours } from '../helpers';

vi.mock('dashboard/api/clinicSetup');
vi.mock('dashboard/api/clinicUnits');
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const setup = () => {
  let api;
  mount(
    defineComponent({
      setup() {
        api = useGuidedSetup();
        return () => null;
      },
    }),
    {
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    }
  );
  return api;
};

const payload = {
  clinic: {
    name: 'Renove',
    email: 'contato@renove.com.br',
    responsible: 'Ana',
    whatsapp: '11988776655',
  },
  plan: { units: 1, professionals: 1 },
  counts: {
    insurers: 0,
    price_tables: 0,
    procedures: 0,
    professionals: 0,
    private_only: false,
  },
  onboarding_completed_at: null,
  units: [],
};

describe('useGuidedSetup', () => {
  beforeEach(() => {
    ClinicSetupAPI.show.mockResolvedValue({ data: { payload } });
    ClinicSetupAPI.update.mockResolvedValue({});
  });

  it('saves the clinic in the background, then a unit, and unlocks the next block', async () => {
    const wizard = setup();
    await wizard.load('');
    expect(wizard.state.current).toBe('clinic');
    expect(wizard.progress.value).toBe(20);
    expect(wizard.blocks.value.map(block => block.isUnlocked)).toEqual([
      true,
      true,
      false,
      false,
      false,
    ]);

    await wizard.advance();
    await wizard.queue.drain();
    expect(ClinicSetupAPI.update).toHaveBeenCalledWith(payload.clinic);
    expect(wizard.state.current).toBe('units');
    expect(wizard.missing.value).toBe('GUIDED_SETUP.BLOCKS.UNITS.MISSING');

    wizard.openUnit(0);
    Object.assign(wizard.state.unitEditing.draft, {
      name: 'Centro',
      zip_code: '01409002',
      street: 'Rua A',
      number: '1',
      city: 'SP',
      state: 'SP',
      phone: '1134567890',
    });
    wizard.state.unitEditing.draft.business_hours = applyHours(
      wizard.state.unitEditing.draft.business_hours,
      [1],
      '08:00',
      '18:00'
    );
    expect(wizard.missing.value).toBe('');
    ClinicUnitsAPI.create.mockResolvedValue({
      data: {
        payload: {
          id: 9,
          name: 'Centro',
          zip_code: '01409002',
          street: 'Rua A',
          number: '1',
          city: 'SP',
          state: 'SP',
          phones: [{ sector: 'Atendimento', number: '1134567890' }],
          business_hours: [
            { weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' },
          ],
        },
      },
    });
    await wizard.advance();
    await flushPromises();

    expect(ClinicUnitsAPI.create).toHaveBeenCalledWith(
      expect.objectContaining({ name: 'Centro', zip_code: '01409002' })
    );
    expect(wizard.state.unitEditing).toBeNull();
    expect(wizard.state.slots[0].id).toBe(9);
    expect(wizard.missing.value).toBe('');

    await wizard.advance();
    expect(wizard.state.current).toBe('insurers');
    expect(wizard.progress.value).toBe(40);
    wizard.back();
    expect(wizard.state.current).toBe('units');
  });

  it('opens on Unidades when a later block is asked for without a ready unit', async () => {
    const wizard = setup();
    await wizard.load('procedures');
    expect(wizard.state.current).toBe('units');
  });
});
